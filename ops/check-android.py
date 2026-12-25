"""Verify the mobile release archive, including Godot's imported resources."""
import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "client-godot"
cuts = {(r["actor"], r["take"]): r for r in json.loads(
    (root.parent / "scripts/cinema/native-cuts.json").read_text())}
with zipfile.ZipFile(sys.argv[1]) as apk:
    files = set(apk.namelist())
    if apk.testzip():
        raise ValueError("APK CRC failure")
    retired = re.compile(
        r"^assets/(?:build/|tests/|assets/(?:models|animations|shaders|videos|textures)/"
        r"|assets/voices/(?:[0-7]/|zheng[.]json)|assets/fonts/(?:DelaGothic|Anton-)"
        r"|scripts/fx/(?:TableFx3D|MangaOverlay|HeroCutInStage|HeroRig3D)"
        r"|[.]godot/imported/(?:DelaGothic|Anton-|chip[.]png|card_back[.]png|zheng_c03[.]wav))"
        r"|[.](?:p12|pem|pass|keystore|jks)$"
    )
    for path in files:
        if retired.search(path):
            raise ValueError(f"Unexpected {path}")

    def resource(path):
        name = "assets/assets/" + path
        if name in files:
            return
        meta = apk.read(name + ".import").decode()
        targets = re.findall(r'path(?:\.\w+)?="res://([^"]+)"', meta)
        if not any("assets/" + t in files for t in targets):
            raise ValueError(f"Missing imported data for {path}")

    def manifest(name):
        data = apk.read("assets/assets/voices/" + name)
        if data != (root / "assets/voices" / name).read_bytes():
            raise ValueError(f"Stale {name}")
        return json.loads(data)

    cast = manifest("cast.json")
    portraits = manifest("portraits.json")
    dealer = manifest("dealer-motion.json")
    videos = set()
    hevc = "--hevc" in sys.argv
    if hevc:
        catalog = json.loads(apk.read("assets/assets/voices/hevc.json"))
        media = root / "build/hevc/full"
        reports = {"res://assets/cast/" + r["path"]: r for r in json.loads((media / "results.json").read_text())}
        encoder = (root.parent / "scripts/cinema/hevc/encode_all.py").read_bytes()
        if set(catalog) != set(reports) or any(f.endswith(".ogv") for f in files):
            raise ValueError("Invalid HEVC catalog or redundant legacy video")

    def video(path):
        if path in videos or not path.startswith("res://assets/") or ".." in path:
            raise ValueError(f"Unexpected video reference {path}")
        videos.add(path)
        relative = path.removeprefix("res://")
        if hevc:
            record = reports[path]
            target = path.removesuffix(".ogv") + ".mp4"
            expected = {k: record[k] for k in ("width", "height", "seconds", "audio")}
            expected["file"] = target
            if (catalog[path] != expected
                    or hashlib.sha256((root / relative).read_bytes() + encoder).hexdigest() != record["key"]
                    or hashlib.sha256(apk.read(target.replace("res://", "assets/"))).hexdigest() != record["hash"]):
                raise ValueError(f"Stale HEVC video {path}")
            return
        if apk.read("assets/" + relative) != (root / relative).read_bytes():
            raise ValueError(f"Stale video {path}")

    if set(portraits) != {actor["slug"] for actor in cast.values()}:
        raise ValueError("Portrait roster differs from cast")
    table = manifest("table-clips.json")
    if set(table) != set(portraits):
        raise ValueError("Table roster differs from cast")
    banks = manifest("manifest.json")["chars"]
    if not 5 <= len(cast) <= 99 or set(cast) != set(map(str, range(len(cast)))) or set(banks) != {"99"}:
        raise ValueError("Unexpected cast or fallback voice IDs")
    for key, actor in cast.items():
        banks[key] = actor["voices"]
        base = "cast/" + actor["slug"] + "/"
        counts = [len(actor[k]) for k in ("movies", "art", "sounds")]
        expected = [66, 17, 6] if int(key) < 5 else [72, 6, 6]
        if counts != expected or not {"P01", "P01B", "P02", "P03", "P04", "P05"} <= actor["art"].keys():
            raise ValueError(f"Incomplete {base}")
        for take, movie in actor["movies"].items():
            if movie["tempo"] != 1:
                raise ValueError(f"Retimed voice {base}{take}")
            if take[:3] in ("T05", "T06", "T07", "T08", "T09", "T10") and movie["seconds"] != 2:
                raise ValueError(f"Unexpected ordinary action duration {base}{take}")
            if take[:3] in ("T11", "C02", "C03") and movie["seconds"] != 3:
                raise ValueError(f"Unexpected big action duration {base}{take}")
            if not movie["path"].startswith("res://assets/" + base):
                raise ValueError(f"Unexpected actor directory: {movie['path']}")
            video(movie["path"])
            cut = cuts[actor["slug"], take]
            data = (root / movie["path"].removeprefix("res://")).read_bytes()
            if (hashlib.sha256(data).hexdigest() != cut["sha256"]
                    or movie["seconds"] != cut["frames"] / cut["fps"]
                    or movie["delay"] != cut["delay"] or movie["voice"] != cut["voice"]):
                raise ValueError(f"Native edit mismatch {base}{take}")
        # Table-only overrides share the C03 video for the T11 fallback.
        clips = table[actor["slug"]]
        required = {t for t in actor["movies"] if t[:3] not in
                    ("D01", "D02", "D03", "D05", "C01", "C04")}
        if actor["slug"] == "zheng-haonan":
            required.remove("T07")
            video(f"res://assets/{base}table-small.ogv")
        if set(clips) != required or clips["T11"] != clips["C03"]:
            raise ValueError(f"Incomplete table overrides for {base}")
        for take, spec in clips.items():
            if take == "T11":
                continue
            if (spec["path"] != f"res://assets/{base}table/{take}.ogv"
                    or not 0 < spec["seconds"] <= 6):
                raise ValueError(f"Invalid table clip {base}{take}")
            video(spec["path"])
        # RoomTransition resolves these two clips directly through CinemaCast.asset.
        for transition in ("room_in", "room_out"):
            video(f"res://assets/{base}{transition}.ogv")
        slots = portraits[actor["slug"]]
        if set(slots) != {"P01", "P01B", "P02"}:
            raise ValueError(f"Incomplete portraits for {base}")
        voices = {clip["id"] for group in banks[key].values() for clip in group}
        for slot, spec in slots.items():
            if (spec["path"] != f"res://assets/{base}{slot}-intro.ogv"
                    or slot not in actor["art"] or spec["voice"] not in voices
                    or spec["music"] not in actor["sounds"]
                    or not 0 <= spec["delay"] < spec["seconds"]):
                raise ValueError(f"Invalid portrait {base}{slot}")
            video(spec["path"])
        for field, ext in (("art", ".png"), ("sounds", ".wav")):
            for item in actor[field]:
                resource(base + item + ext)
    expected = {event + "_" + suffix: event
                for event in ("deal", "flop", "turn", "river", "wink", "win", "split")
                for suffix in ("a" if event in ("win", "split") else "ab")}
    if {key: spec["event"] for key, spec in dealer.items()} != expected:
        raise ValueError("Unexpected dealer actions")
    video("res://assets/cast/dealer/room.ogv")
    for key, spec in dealer.items():
        if (not 0 <= spec["variant"] < len(banks["99"][spec["event"]])
                or not 0 <= spec["delay"] < spec["seconds"]):
            raise ValueError(f"Invalid dealer cue {key}")
        video(f"res://assets/cast/dealer/{key}.ogv")
    packaged = {f for f in files if f.startswith("assets/assets/") and f.endswith(".ogv")}
    expected_videos = {path.replace("res://", "assets/") for path in videos}
    if hevc:
        if set(catalog) != videos:
            raise ValueError("HEVC manifest differs from required videos")
        packaged = {f for f in files if f.endswith(".mp4")}
        expected_videos = {f.removesuffix(".ogv") + ".mp4" for f in expected_videos}
    if packaged != expected_videos:
        raise ValueError(f"Cast video mismatch: {sorted(packaged ^ expected_videos)}")
    resource("cast/zheng-haonan/B2.wav")
    for key, bank in banks.items():
        clips = {clip["f"] for group in bank.values() for clip in group}
        if key in cast:
            omitted = {28,29,31,32,33,35,36,37,38,39} if cast[key]['slug']=='yume' else set()
            expected_ids = {f'V{i:02}' for i in range(1,121+len(omitted)) if i not in omitted}
            if {clip['id'] for group in bank.values() for clip in group} != expected_ids:
                raise ValueError(f'Voice IDs differ for {key}')
        if not clips or (key in cast and len(clips) != len(expected_ids)):
            raise ValueError(f"Incomplete voices for {key}")
        for clip in clips:
            resource("voices/" + clip)
    print(f"APK validated: {len(cast)} actors, {len(videos)} videos including {3*len(cast)} portraits, "
          f"{len(dealer)} dealer actions and room loop, {sum(len(a['art']) for a in cast.values())} images, {6*len(cast)} sounds, {len(banks)} voice banks")

    # Report actual APK download cost, including the effect of ZIP compression.
    sizes = {}
    for entry in apk.infolist():
        category = {".ogv": "video", ".mp4": "video", ".so": "native", ".ctex": "textures",
                    ".sample": "samples", ".fontdata": "fonts"}.get(
                        Path(entry.filename).suffix, "other")
        sizes[category] = sizes.get(category, 0) + entry.compress_size
    print(f"APK {Path(sys.argv[1]).stat().st_size / 1048576:.1f} MiB including ZIP overhead")
    for category, size in sorted(sizes.items(), key=lambda item: -item[1]):
        print(f"  {category}: {size / 1048576:.1f} MiB")
