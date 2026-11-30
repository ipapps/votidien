"""Draws the logos of the fictitious parties, then writes the photos and the
logos of this folder into local_seed.sql. Run from server/tool/:

    python3 -I local_images/embed.py

The logos come from logos.html, one Chrome screenshot each, on a transparent
ground. The photos are the avatars of photos/, as they are.
"""

import base64
import os
import pathlib
import re
import subprocess

here = pathlib.Path(__file__).resolve().parent
seed = here.parent / "local_seed.sql"
chrome = os.environ.get(
    "CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
)
ids = sorted(png.stem for png in (here / "photos").glob("*.png"))

for candidate in ids:
    subprocess.run(
        [
            chrome,
            "--headless=new",
            "--disable-gpu",
            "--hide-scrollbars",
            "--force-device-scale-factor=1",
            "--default-background-color=00000000",
            "--window-size=600,200",
            f"--screenshot={here / 'logos' / (candidate + '.png')}",
            f"file://{here / 'logos.html'}#{candidate}",
        ],
        check=True,
        capture_output=True,
    )
    # Cut the empty room around the drawing, as a real logo has none.
    logo = here / "logos" / f"{candidate}.png"
    subprocess.run(
        ["magick", logo, "-trim", "+repage", "-bordercolor", "none",
         "-border", "8", logo],
        check=True,
    )

sql = seed.read_text(encoding="utf-8")
for table, folder in (("candidate_photos", "photos"), ("candidate_logos", "logos")):
    for candidate in ids:
        png = here / folder / f"{candidate}.png"
        data = base64.b64encode(png.read_bytes()).decode("ascii")
        pattern = re.compile(
            rf"(INSERT INTO {table} \(candidate_id, image\) VALUES \('"
            + re.escape(candidate)
            + r"', decode\(')[^']*(', 'base64'\)\);)"
        )
        sql, count = pattern.subn(lambda m: m.group(1) + data + m.group(2), sql)
        if count != 1:
            raise SystemExit(f"{table} {candidate} : {count} ligne(s), une attendue")
        print(f"{folder}/{candidate}.png : {png.stat().st_size} octets")

seed.write_text(sql, encoding="utf-8")
