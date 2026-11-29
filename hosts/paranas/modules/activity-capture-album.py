"""Add existing Activity Capture assets to an Immich album."""

import json
from pathlib import Path
import sys
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen
from uuid import UUID


def is_capture(path, captures):
    return path.is_relative_to(captures) and ".." not in path.parts and path.suffix.lower() == ".jpg"


def sync_album(request, captures, album_id):
    page = 1
    added = 0
    rejected = 0
    while True:
        assets = request(
            "POST",
            "/search/metadata",
            {"originalPath": f"{captures}/", "isOffline": False, "size": 250, "page": page},
        )["assets"]
        ids = [asset["id"] for asset in assets["items"] if is_capture(Path(asset["originalPath"]), captures)]
        if ids:
            results = request("PUT", f"/albums/{album_id}/assets", {"ids": ids})
            if {result["id"] for result in results} != set(ids):
                raise ValueError("Immich returned incomplete album results")
            added += sum(result["success"] for result in results)
            rejected += sum(
                not result["success"] and result.get("error") != "duplicate" for result in results
            )

        if assets["nextPage"] is None:
            break
        next_page = int(assets["nextPage"])
        if next_page <= page:
            raise ValueError("Immich returned an invalid next search page")
        page = next_page

    print(f"Added {added} captures to the Immich album.")
    if rejected:
        raise ValueError(f"Immich rejected {rejected} captures")


def main(api, captures, credential):
    settings = json.loads(Path(credential).read_text())
    album_id = str(UUID(settings["albumId"]))
    key = settings["apiKey"].strip()
    if not key:
        raise ValueError("The Immich API key is empty")

    def request(method, path, data):
        req = Request(
            f"{api}{path}",
            data=json.dumps(data).encode(),
            headers={"Content-Type": "application/json", "x-api-key": key},
            method=method,
        )
        with urlopen(req, timeout=30) as response:
            return json.load(response)

    sync_album(request, Path(captures), album_id)


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except HTTPError as error:
        raise SystemExit(f"Immich API returned HTTP {error.code}") from None
    except (URLError, OSError, KeyError, ValueError) as error:
        raise SystemExit(f"Activity Capture album sync failed: {error}") from None
