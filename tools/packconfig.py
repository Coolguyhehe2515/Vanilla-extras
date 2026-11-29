"""Reads config.toml, selects materials, writes manifest.json and builds .mcpack files."""

import fnmatch
import json
import os
import re
import uuid
import zipfile

try:
    import tomllib
except ImportError:  # Python < 3.11
    try:
        import tomli as tomllib
    except ImportError:
        tomllib = None

PLATFORMS = ("android", "ios", "windows", "multiplatform")


class ConfigError(Exception):
    pass


def _require(condition, message):
    if not condition:
        raise ConfigError(message)


def _string_list(value, key):
    _require(isinstance(value, list) and all(isinstance(v, str) for v in value),
             f"{key} must be a list of strings")
    return value


def _version(value, key):
    _require(isinstance(value, list) and len(value) == 3
             and all(type(v) is int and v >= 0 for v in value),
             f"{key} must be three whole numbers, e.g. [1, 0, 0]")
    return value


def load_config(path):
    _require(tomllib is not None, "Python older than 3.11 needs: pip install tomli")
    _require(os.path.isfile(path), f"Config file not found: {path}")
    try:
        with open(path, "rb") as f:
            data = tomllib.load(f)
    except (tomllib.TOMLDecodeError, UnicodeDecodeError) as e:
        raise ConfigError(f"{os.path.basename(path)}: {e}")

    for section in ("pack", "build", "materials"):
        _require(isinstance(data.get(section), dict), f"Missing [{section}] section")
    pack, build, materials = data["pack"], data["build"], data["materials"]

    for key in ("name", "description"):
        _require(isinstance(pack.get(key), str) and pack[key].strip(), f"pack.{key} is required")
    _version(pack.get("version"), "pack.version")
    _version(pack.get("min_engine_version"), "pack.min_engine_version")
    for key in ("header_uuid", "module_uuid"):
        try:
            uuid.UUID(str(pack.get(key)))
        except ValueError:
            raise ConfigError(f"pack.{key} must be a valid UUID")
    _require(uuid.UUID(pack["header_uuid"]) != uuid.UUID(pack["module_uuid"]),
             "pack.header_uuid and pack.module_uuid must be different")
    _string_list(pack.get("authors", []), "pack.authors")
    for key in ("url", "icon"):
        _require(isinstance(pack.get(key, ""), str), f"pack.{key} must be a string")

    platforms = _string_list(build.get("platforms"), "build.platforms")
    _require(platforms, "build.platforms is empty")
    for p in platforms:
        _require(p in PLATFORMS, f"Unknown platform '{p}'. Options: {', '.join(PLATFORMS)}")
    _require(isinstance(build.get("base_version", "latest"), str),
             "build.base_version must be a string")

    _require(_string_list(materials.get("include"), "materials.include"),
             "materials.include is empty")
    _string_list(materials.get("exclude", []), "materials.exclude")
    return data


def match_materials(pattern, available):
    """Case-insensitive name or wildcard match."""
    return [m for m in available if fnmatch.fnmatchcase(m.lower(), pattern.lower())]


def select_materials(config, available):
    section = config["materials"]
    selected = set()
    for key in ("include", "exclude"):
        for pattern in section.get(key, []):
            found = match_materials(pattern, available)
            _require(found, f"materials.{key}: '{pattern}' matches no folder in materials/")
            if key == "include":
                selected.update(found)
            else:
                selected.difference_update(found)
    _require(selected, "No materials left after applying include/exclude")
    return [m for m in available if m in selected]


def make_manifest(config):
    pack = config["pack"]
    manifest = {
        "format_version": 2,
        "header": {
            "name": pack["name"],
            "description": pack["description"],
            "uuid": pack["header_uuid"],
            "version": pack["version"],
            "min_engine_version": pack["min_engine_version"],
        },
        "modules": [{
            "type": "resources",
            "uuid": pack["module_uuid"],
            "version": pack["version"],
        }],
    }
    metadata = {}
    if pack.get("authors"):
        metadata["authors"] = pack["authors"]
    if pack.get("url"):
        metadata["url"] = pack["url"]
    if metadata:
        manifest["metadata"] = metadata
    return manifest


def version_string(config):
    return ".".join(str(v) for v in config["pack"]["version"])


def write_mcpack(config, root_dir, platform_name, materials, build_dir, dist_dir):
    """Package only the selected materials, so stale files in build/ are never shipped."""
    bins = [(m, os.path.join(build_dir, platform_name, f"{m}.material.bin")) for m in materials]
    missing = [m for m, path in bins if not os.path.isfile(path)]
    _require(not missing, f"Compiled files missing for: {', '.join(missing)}")

    icon = config["pack"].get("icon")
    icon_path = os.path.join(root_dir, icon) if icon else None
    _require(not icon_path or os.path.isfile(icon_path), f"pack.icon not found: {icon}")

    slug = re.sub(r"[^A-Za-z0-9._-]+", "-", config["pack"]["name"]).strip("-") or "pack"
    os.makedirs(dist_dir, exist_ok=True)
    out_path = os.path.join(dist_dir, f"{slug}-{version_string(config)}-{platform_name}.mcpack")

    with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("manifest.json", json.dumps(make_manifest(config), indent=2))
        if icon_path:
            zf.write(icon_path, "pack_icon.png")
        for name, path in bins:
            zf.write(path, f"renderer/materials/{name}.material.bin")
    return out_path
