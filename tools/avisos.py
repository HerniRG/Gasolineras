#!/usr/bin/env python3
"""Publica en CloudKit las bajadas de precio respecto a ayer.

Cada iPhone está suscrito a las de sus favoritas y Apple le envía la notificación.
No guarda estado: el nombre de cada registro incluye el día y el precio, así que
ejecutarlo varias veces no repite avisos.
"""
import argparse, base64, datetime, hashlib, json, os, subprocess, sys, urllib.request
from zoneinfo import ZoneInfo

API = "https://energia.serviciosmin.gob.es/ServiciosRESTCarburantes/PreciosCarburantes/"
CONTAINER = "iCloud.herni.rg.EstacionesDeServicio"
CLOUDKIT = "https://api.apple-cloudkit.com"
MADRID = ZoneInfo("Europe/Madrid")
MINIMUM_DROP = 0.005

# Los mismos nombres que FuelType en la app, con el campo del Ministerio
FUELS = {
    "Gasolina 95": "Precio Gasolina 95 E5",
    "Gasolina 95 Premium": "Precio Gasolina 95 E5 Premium",
    "Gasolina 98": "Precio Gasolina 98 E5",
    "Gasóleo A": "Precio Gasoleo A",
    "Gasóleo Premium": "Precio Gasoleo Premium",
    "Diésel Renovable": "Precio Diésel Renovable",
    "Gasóleo B": "Precio Gasoleo B",
    "GLP": "Precio Gases licuados del petróleo",
    "GNC": "Precio Gas Natural Comprimido",
    "GNL": "Precio Gas Natural Licuado",
    "Hidrógeno": "Precio Hidrogeno",
    "Bioetanol": "Precio Bioetanol",
    "Biodiesel": "Precio Biodiesel",
    "AdBlue": "Precio Adblue",
}


def stations(path):
    request = urllib.request.Request(API + path, headers={"Accept": "application/json"})
    with urllib.request.urlopen(request, timeout=180) as response:
        rows = json.load(response).get("ListaEESSPrecio") or []
    return {row["IDEESS"]: row for row in rows}


def number(text):
    try:
        return float(text.replace(",", "."))
    except (AttributeError, ValueError):
        return None


def euros(value):
    return f"{value:.3f}".replace(".", ",") + " €"


def find_drops(today, before, day):
    for station_id, row in today.items():
        old_row = before.get(station_id)
        if not old_row:
            continue
        for fuel, field in FUELS.items():
            new, old = number(row.get(field)), number(old_row.get(field))
            if new is None or old is None or old - new < MINIMUM_DROP - 0.00001:
                continue
            key = f"{station_id}|{fuel}|{day}|{new:.3f}"
            yield record("Bajada", hashlib.sha256(key.encode()).hexdigest(), {
                "stationID": station_id,
                "fuel": fuel,
                "bajada": round(old - new, 3),
                "nombre": row.get("Rótulo", "").strip(),
                "precio": euros(new),
                "antes": euros(old),
                "localidad": row.get("Localidad", "").strip().title(),
                "dia": day,
            })


def record(kind, name, fields):
    types = {"bajada": "DOUBLE", "dia": "INT64", "fecha": "TIMESTAMP"}
    return {"recordType": kind, "recordName": name,
            "fields": {key: {"value": value, **({"type": types[key]} if key in types else {})}
                       for key, value in fields.items()}}


class CloudKit:
    def __init__(self, environment, key_id, key_path):
        self.path = f"/database/1/{CONTAINER}/{environment}/public"
        self.key_id, self.key_path = key_id, key_path

    def post(self, operation, body):
        payload = json.dumps(body).encode()
        date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        subpath = f"{self.path}/{operation}"
        message = f"{date}:{base64.b64encode(hashlib.sha256(payload).digest()).decode()}:{subpath}"
        signature = subprocess.run(["openssl", "dgst", "-sha256", "-sign", self.key_path],
                                   input=message.encode(), capture_output=True, check=True).stdout
        request = urllib.request.Request(CLOUDKIT + subpath, data=payload, headers={
            "Content-Type": "application/json",
            "X-Apple-CloudKit-Request-KeyID": self.key_id,
            "X-Apple-CloudKit-Request-ISO8601Date": date,
            "X-Apple-CloudKit-Request-SignatureV1": base64.b64encode(signature).decode(),
        })
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                return json.load(response)
        except urllib.error.HTTPError as error:
            sys.exit(f"CloudKit respondió {error.code}: {error.read().decode()}")

    def modify(self, kind, records):
        """Devuelve cuántos se han guardado; los que ya existían no cuentan como error."""
        saved, errors = 0, {}
        for start in range(0, len(records), 200):
            operations = [{"operationType": kind, "record": item} for item in records[start:start + 200]]
            for result in self.post("records/modify", {"operations": operations, "atomic": False})["records"]:
                code = result.get("serverErrorCode")
                if not code:
                    saved += 1
                elif code not in ("CONFLICT", "EXISTS"):
                    errors[code] = result.get("reason", "")
        if errors:
            sys.exit(f"CloudKit rechazó registros: {errors}")
        return saved

    def delete_older_than(self, day):
        query = {"query": {"recordType": "Bajada", "filterBy": [
            {"fieldName": "dia", "comparator": "LESS_THAN", "fieldValue": {"value": day}}]},
            "resultsLimit": 200}
        deleted = 0
        while True:
            old = self.post("records/query", query).get("records", [])
            if not old:
                return deleted
            removed = self.modify("forceDelete", [{"recordName": item["recordName"]} for item in old])
            if not removed:
                return deleted
            deleted += removed


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--entorno", default="development", choices=["development", "production"])
    parser.add_argument("--simular", action="store_true", help="solo cuenta las bajadas, sin publicar")
    parser.add_argument("--prueba", metavar="ID", help="publica una bajada inventada de esa gasolinera")
    args = parser.parse_args()

    cloud = None
    if not args.simular:
        cloud = CloudKit(args.entorno, os.environ["CLOUDKIT_KEY_ID"], os.environ["CLOUDKIT_KEY_FILE"])
    now = datetime.datetime.now(MADRID)
    day = int(now.strftime("%Y%m%d"))

    if args.prueba:
        test = record("Bajada", f"prueba-{now.timestamp():.0f}", {
            "stationID": args.prueba, "fuel": "Gasolina 95", "bajada": 0.1, "nombre": "PRUEBA",
            "precio": "1,000 €", "antes": "1,100 €", "localidad": "Aviso de prueba", "dia": day})
        print("Publicados:", cloud.modify("create", [test]))
        return

    today = stations("EstacionesTerrestres/")
    yesterday = (now - datetime.timedelta(days=1)).strftime("%d-%m-%Y")
    before = stations(f"EstacionesTerrestresHist/{yesterday}")
    if not today or not before:
        print("El Ministerio no ha devuelto precios; se deja para la próxima vez.")
        return
    drops = list(find_drops(today, before, day))
    print(f"{len(today)} gasolineras, {len(drops)} bajadas respecto a {yesterday}")
    if args.simular:
        return

    print("Publicadas:", cloud.modify("create", drops))
    # Con esto la app sabe que los avisos del servidor siguen funcionando
    cloud.modify("forceUpdate", [record("Estado", "latido", {"fecha": int(now.timestamp() * 1000)})])
    print("Antiguas borradas:", cloud.delete_older_than(int((now - datetime.timedelta(days=5)).strftime("%Y%m%d"))))


if __name__ == "__main__":
    main()
