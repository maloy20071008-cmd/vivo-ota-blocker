#!/usr/bin/env python3
"""Create the module ZIP with fixed order, timestamps, modes, and encoding."""

from pathlib import Path
import sys
from zipfile import ZIP_STORED, ZipFile, ZipInfo


RUNTIME_ROOTS = (
    "module.prop",
    "system.prop",
    "config.prop",
    "customize.sh",
    "service.sh",
    "uninstall.sh",
    "webui-action.sh",
    "lib",
    "webroot",
    "zygisk",
    "META-INF",
)
EXECUTABLES = {
    "customize.sh",
    "service.sh",
    "uninstall.sh",
    "webui-action.sh",
    "lib/vivo_state.sh",
    "lib/google_update.sh",
    "lib/vivo_ota.sh",
    "META-INF/com/google/android/update-binary",
}
FIXED_TIMESTAMP = (2000, 1, 1, 0, 0, 0)


def runtime_files(module_dir: Path) -> list[Path]:
    files: list[Path] = []
    for relative in RUNTIME_ROOTS:
        source = module_dir / relative
        if source.is_dir():
            files.extend(path for path in source.rglob("*") if path.is_file())
        elif source.is_file():
            files.append(source)
        else:
            raise FileNotFoundError(f"missing runtime path: {relative}")
    return sorted(files, key=lambda path: path.relative_to(module_dir).as_posix())


def write_archive(module_dir: Path, archive_path: Path) -> None:
    with ZipFile(archive_path, "w", compression=ZIP_STORED, allowZip64=False) as archive:
        for source in runtime_files(module_dir):
            name = source.relative_to(module_dir).as_posix()
            mode = 0o100755 if name in EXECUTABLES else 0o100644
            info = ZipInfo(name, date_time=FIXED_TIMESTAMP)
            info.create_system = 3
            info.compress_type = ZIP_STORED
            info.external_attr = mode << 16
            archive.writestr(info, source.read_bytes())


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: deterministic_zip.py MODULE_DIR ARCHIVE", file=sys.stderr)
        return 2
    write_archive(Path(sys.argv[1]), Path(sys.argv[2]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
