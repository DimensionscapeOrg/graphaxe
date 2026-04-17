#!/usr/bin/env python3
from __future__ import annotations

import argparse
import shutil
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable, Sequence


SHOWCASE_ROOT = Path(__file__).resolve().parents[1]
SWARM_ROOT = SHOWCASE_ROOT / "swarm"
RAW_ROOT = SHOWCASE_ROOT / "baseline_raw" / "swarm"
LICENSES_ROOT = SHOWCASE_ROOT / "licenses"
LEGACY_EXTENSION_ROOT = SHOWCASE_ROOT / "_tmp_space_shooter_extension"
LEGACY_REMASTERED_ROOT = SHOWCASE_ROOT / "_tmp_asset_sources" / "kenney_space_shooter_remastered"
LEGACY_PLANETS_ROOT = SHOWCASE_ROOT / "_tmp_asset_sources" / "kenney_planets"
LEGACY_BACKDROP = SHOWCASE_ROOT / "_tmp_asset_sources" / "space_backdrop.png"


@dataclass(frozen=True)
class CopySpec:
    source: Path
    relative_target: Path


@dataclass(frozen=True)
class ImportInputs:
    extension_root: Path
    remastered_root: Path
    planets_root: Path
    backdrop: Path
    explosion_dir: Path


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Refresh the committed Fleet Conduit orbital-defense art set into swarm/ and baseline_raw/swarm/."
    )
    parser.add_argument(
        "--extension-root",
        type=Path,
        help="Extracted root for Kenney Space Shooter Extension. Required unless the legacy repo-local staging folder is present.",
    )
    parser.add_argument(
        "--remastered-root",
        type=Path,
        help="Extracted root for Kenney Space Shooter Remastered. Required unless the legacy repo-local staging folder is present.",
    )
    parser.add_argument(
        "--planets-root",
        type=Path,
        help="Extracted root for Kenney Planets. Required unless the legacy repo-local staging folder is present.",
    )
    parser.add_argument(
        "--backdrop",
        type=Path,
        help="Downloaded space backdrop image. Required unless the legacy repo-local staging file is present.",
    )
    parser.add_argument(
        "--explosion-dir",
        type=Path,
        default=SHOWCASE_ROOT / "fx" / "explosion",
        help="Directory containing the local 90-frame explosion sequence.",
    )
    parser.add_argument(
        "--keep-existing",
        action="store_true",
        help="Do not wipe swarm/ and baseline_raw/swarm/ before importing.",
    )
    return parser.parse_args()


def ensure_exists(path: Path, label: str) -> None:
    if not path.exists():
        raise FileNotFoundError(f"{label} was not found: {path}")


def resolve_input(path: Path | None, legacy_path: Path, flag: str, label: str) -> Path:
    if path is not None:
        return path
    if legacy_path.exists():
        return legacy_path
    raise FileNotFoundError(f"{label} was not provided. Pass {flag} with the source path.")


def resolve_inputs(args: argparse.Namespace) -> ImportInputs:
    return ImportInputs(
        extension_root=resolve_input(args.extension_root, LEGACY_EXTENSION_ROOT, "--extension-root", "Extension root"),
        remastered_root=resolve_input(args.remastered_root, LEGACY_REMASTERED_ROOT, "--remastered-root", "Remastered root"),
        planets_root=resolve_input(args.planets_root, LEGACY_PLANETS_ROOT, "--planets-root", "Planets root"),
        backdrop=resolve_input(args.backdrop, LEGACY_BACKDROP, "--backdrop", "Backdrop image"),
        explosion_dir=args.explosion_dir,
    )


def clean_directory(path: Path) -> None:
    if path.exists():
        shutil.rmtree(path)
    path.mkdir(parents=True, exist_ok=True)


def select_sorted(directory: Path, limit: int | None = None, pattern: str = "*.png") -> list[Path]:
    files = sorted(path for path in directory.glob(pattern) if path.is_file())
    return files if limit is None else files[:limit]


def prefixed_specs(files: Sequence[Path], target_dir: str, prefix: str) -> list[CopySpec]:
    specs: list[CopySpec] = []
    for path in files:
        specs.append(CopySpec(path, Path(target_dir) / f"{prefix}{path.name}"))
    return specs


def numbered_specs(files: Sequence[Path], target_dir: str, prefix: str) -> list[CopySpec]:
    specs: list[CopySpec] = []
    for index, path in enumerate(files):
        specs.append(CopySpec(path, Path(target_dir) / f"{prefix}{index:02d}{path.suffix.lower()}"))
    return specs


def copy_specs(specs: Iterable[CopySpec], destinations: Sequence[Path]) -> int:
    count = 0
    for spec in specs:
        ensure_exists(spec.source, "Source asset")
        for root in destinations:
            target = root / spec.relative_target
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(spec.source, target)
        count += 1
    return count


def write_text(path: Path, contents: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(contents.strip() + "\n", encoding="utf-8")


def copy_license(source: Path, destination_name: str) -> None:
    ensure_exists(source, "License file")
    target = LICENSES_ROOT / destination_name
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, target)


def build_specs(inputs: ImportInputs) -> list[CopySpec]:
    extension_root = inputs.extension_root
    remastered_root = inputs.remastered_root
    planets_root = inputs.planets_root

    for path, label in [
        (extension_root, "Extension root"),
        (remastered_root, "Remastered root"),
        (planets_root, "Planets root"),
        (inputs.backdrop, "Backdrop image"),
        (inputs.explosion_dir, "Explosion directory"),
    ]:
        ensure_exists(path, label)

    specs: list[CopySpec] = []
    specs.append(CopySpec(inputs.backdrop, Path("background") / "orbital_backdrop.png"))

    specs.extend(numbered_specs(select_sorted(planets_root / "Planets", 10), "celestial", "planet_"))

    remastered_png = remastered_root / "PNG"
    extension_sprites = extension_root / "PNG" / "Sprites"

    traffic_specs: list[CopySpec] = []
    traffic_specs.extend(prefixed_specs(select_sorted(remastered_png, None, "playerShip*.png"), "traffic/ships", "rem_"))
    traffic_specs.extend(prefixed_specs(select_sorted(remastered_png, None, "ufo*.png"), "traffic/ships", "rem_"))
    traffic_specs.extend(prefixed_specs(select_sorted(remastered_png / "Enemies", 10), "traffic/ships", "rem_"))
    traffic_specs.extend(prefixed_specs(select_sorted(extension_sprites / "Ships"), "traffic/ships", "ext_"))
    traffic_specs.extend(prefixed_specs(select_sorted(extension_sprites / "Rockets"), "traffic/rockets", "ext_"))
    specs.extend(traffic_specs)

    specs.extend(prefixed_specs(select_sorted(extension_sprites / "Building", 12), "structures/building", "ext_"))
    specs.extend(prefixed_specs(select_sorted(extension_sprites / "Station", 16), "structures/station", "ext_"))

    specs.extend(prefixed_specs(select_sorted(extension_sprites / "Astronauts", 12), "props/astronauts", "ext_"))
    specs.extend(prefixed_specs(select_sorted(extension_sprites / "Parts", 16), "props/cargo", "ext_"))
    specs.extend(prefixed_specs(select_sorted(extension_sprites / "Rocket parts", 12), "props/rigging", "ext_"))
    specs.extend(prefixed_specs(select_sorted(remastered_png / "Power-ups", 8), "props/powerups", "rem_"))

    specs.extend(prefixed_specs(select_sorted(extension_sprites / "Meteors"), "hazards/meteors", "ext_"))
    specs.extend(prefixed_specs(select_sorted(remastered_png / "Meteors", 8), "hazards/meteors", "rem_"))

    specs.extend(prefixed_specs(select_sorted(remastered_png / "Lasers", 24), "projectiles/lasers", "rem_"))
    specs.extend(prefixed_specs(select_sorted(extension_sprites / "Missiles", 16), "projectiles/missiles", "ext_"))

    explosion_specs = []
    for path in select_sorted(inputs.explosion_dir, None, "*.png"):
        stem = path.stem
        digits = "".join(ch for ch in stem if ch.isdigit())
        frame = int(digits[-4:]) if len(digits) >= 4 else len(explosion_specs) + 1
        explosion_specs.append(CopySpec(path, Path("effects") / "explosion" / f"explosion_{frame:04d}.png"))
    specs.extend(explosion_specs)
    specs.extend(prefixed_specs(select_sorted(remastered_png / "Effects", 10), "effects/fire", "rem_"))
    specs.extend(prefixed_specs(select_sorted(extension_sprites / "Effects", 6), "effects/bursts", "ext_"))

    return specs


def refresh_licenses(inputs: ImportInputs) -> None:
    copy_license(inputs.planets_root / "License.txt", "kenney_planets_cc0.txt")
    copy_license(inputs.remastered_root / "license.txt", "kenney_space_shooter_remastered_cc0.txt")
    copy_license(inputs.extension_root / "License.txt", "kenney_space_shooter_extension_cc0.txt")

    write_text(
        LICENSES_ROOT / "space_backdrop_cc0.txt",
        """
        Space Backdrop
        ==============

        Source:
        https://opengameart.org/content/space-backdrop

        Author:
        beren77

        License:
        CC0 1.0 Universal
        https://creativecommons.org/publicdomain/zero/1.0/
        """,
    )


def main() -> None:
    args = parse_args()
    try:
        inputs = resolve_inputs(args)
    except FileNotFoundError as error:
        raise SystemExit(str(error))

    if not args.keep_existing:
        clean_directory(SWARM_ROOT)
        clean_directory(RAW_ROOT)
    else:
        SWARM_ROOT.mkdir(parents=True, exist_ok=True)
        RAW_ROOT.mkdir(parents=True, exist_ok=True)

    specs = build_specs(inputs)
    copied = copy_specs(specs, [SWARM_ROOT, RAW_ROOT])
    refresh_licenses(inputs)
    print(f"Imported {copied} normalized assets into {SWARM_ROOT} and {RAW_ROOT}.")


if __name__ == "__main__":
    main()
