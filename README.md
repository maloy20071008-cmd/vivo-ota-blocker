 align="center">
  <img src="docs/assets/banner.png" alt="vivo OTA Blocker — Block OTA updates. Keep control." width="100%">
</p>

# vivo OTA Blocker

A module for vivo / iQOO devices that blocks system updates and fixes abnormal device states. It can be installed with KernelSU or Magisk. The current module version is **v1.9** (`versionCode=190`).

## Download and Installation

- Latest package: [Releases](https://github.com/maloy20071008-cmd/vivo-ota-blocker/releases/latest) (download `block_vivo_ota_v1.9.zip`, then install it in KernelSU / Magisk Manager)
- Full source code and changelog: [GitHub repository](https://github.com/maloy20071008-cmd/vivo-ota-blocker)

> **The source package is not flashable.** Only `block_vivo_ota_v1.9.zip` from GitHub Releases, or the ZIP produced by running `bash build.sh`, is an installable module package. Do not install GitHub's auto-generated Source code ZIP with a module manager.

## Open Source Status and License

The source code published in this repository is released under the **GNU Affero General Public License v3.0** (SPDX: `AGPL-3.0-only`). See [LICENSE](LICENSE) for the full terms. Attribution to the original author, 酷狗贼 (Kugou Zei), and the subsequent maintainer, 鱼鱼 (Yuyu), is retained.

**Zygisk source code still missing:** `module/zygisk/arm64-v8a.so` is a precompiled ARM64 component from the original v1.6 package, containing the `E2EEBypassModule` / `zygisk_module_entry` symbols. Its corresponding C/C++ source code and a separate license statement have not yet been obtained. We therefore cannot claim that this component is fully open source, nor can the binary's original license be inferred from this repository's LICENSE alone.

The `shomykohai/penumbra` project supplied by a user is currently a MediaTek flashing tool written in Rust. It has not been verified as the source of this component, and no penumbra code has been merged into this repository. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for detailed hashes and verification records. Once the correct source code is obtained, the build configuration and license statement should be added along with it.

## Features

- **System update blocking:** Keeps a record of the real version and automatically raises whatever the current version is to the highest future value within the same major version (e.g. `16.1.19.x` / `16.1.20.1` → `16.999.999.999`; the older prefixed `PDxxxx_A_1.20.10` format is also supported). This blocks later OTAs of the same major version without updating the module for each new release. It also disables the vivo / iQOO / bbk update-related packages found on the device and the auto-update settings, restoring them from the records when the module is uninstalled or the switch is turned off.
- **Device support:** Generic property detection for the **entire vivo / iQOO lineup**, covering version properties across multiple generations of Funtouch / OriginOS firmware (`ro.vivo.product.version.incremental`, `ro.vivo.product.version`, `ro.vivo.system.product.version`, `ro.build.version.bbk`, `ro.vivo.build.version.incremental`, `ro.vivo.carton.version`, `ro.vivo.default.version`, `ro.vivo.dyn.*`, etc.). The built-in model table `lib/vivo-models.tsv` identifies 500+ models by public model number and firmware codename, falling back to the raw model name if there is no match.
- Detection of abnormal device and data space notification states, with corresponding property configuration.
- A switch for spoofing system integrity-related properties.
- **Google update blocking:** Merged from block_gpsu v1.7. Disables the Google Play system update components of GMS / GSF / Play Store, abandons staged Mainline sessions, and writes Intent Firewall rules. Supports a WebUI switch, automatic application at boot, and restoration on uninstall.
- **KernelSU WebUI:** Feature switches, device status, and author information. The top-right corner offers instant switching between Simplified Chinese / English / Tiếng Việt / Русский and remembers your last choice.
- **Force-enable e2ee (`e2ee 强开`):** Adjusts the device risk gating of vivo services through the precompiled Zygisk component from the original package. This is **not** a reimplementation of encryption, and it does not guarantee the security, availability, or compatibility of the related services on all models.

## Installation and Risks

1. Back up important data, and make sure you can disable or uninstall the module through your root manager.
2. Install the built module ZIP with KernelSU or Magisk Manager. Recovery installation is not supported.
3. After rebooting, check the configuration and actual status. The native injection features also require a compatible Zygisk environment.

This is not an official vivo project. Blocking system updates may cause you to miss security patches. Property spoofing and changes to device risk gating may affect features such as cloud storage, Find My Device, and the password vault. An "enabled" switch must not be taken as proof that it works on your phone, or as a security guarantee. Current pre-release verification consists of simulated tests on a host machine; **compatibility testing on real devices has not been completed**.

## Building from Source

Requires Bash and Python 3. Running the WebUI tests also requires Node.js 20 or later. Git Bash is recommended on Windows; on Linux, use Bash directly.

```sh
bash tests/test_vivo_state.sh
bash tests/test_vivo_ota.sh
bash tests/test_webui_action.sh
bash tests/test_customize.sh
node tests/test_webui_app.mjs
node tests/test_webui_static.mjs
bash build.sh
```

Output: `block_vivo_ota_v1.9.zip`. The build uses a fixed file order, timestamps, and permissions. Source documentation, tests, and GitHub configuration are not included in the installation package. The model table is generated by `scripts/generate_vivo_models.py` from a public model catalog and works at runtime without that catalog.

**Build limitations:** The current script only packages the files provided; it does not compile the Zygisk `.so` from source. Until the corresponding source code is added, there is no guarantee that this binary can be rebuilt from source.

## Directory Structure

```text
module/                   Module runtime files, WebUI, precompiled Zygisk component
scripts/deterministic_zip.py  Reproducible module ZIP packager
tests/                    Shell and WebUI simulation tests
docs/                     Architecture material, historical design records, and merge sources
.github/workflows/ci.yml   Automated testing and building
```

## Merge Notes

The user-provided `源码包-不可刷入-vivo-ota-block-v1.6.zip` ("source package, not flashable") was taken as the baseline for the new version. After checking it against the local v1.2 project, the v1.6 files were kept to avoid overwriting the newer version with old implementations. The module runtime files from the original package remain byte-for-byte unchanged; license, open source, contribution, and security documentation was added. Local absolute paths in historical design documents have been redacted to `TARGET` / `HOST_HOME`. See [docs/merge-provenance.json](docs/merge-provenance.json) for the list of sources.

The historical design documents are project reference material, not current installation or automated execution instructions. The actual code and tests take precedence.

## Contributing

Please read [CONTRIBUTING.md](CONTRIBUTING.md). The current priority is to obtain the correct source code, build chain, and source license for `E2EEBypassModule`, followed by adding real-device compatibility records. For security issues, see [SECURITY.md](SECURITY.md).
