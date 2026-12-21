# Third-party notices

## Included software

**MenuBarHome / MijiaCore** — MIT License, copyright (c) 2026 jryang1997 (一群小羊说).

- Upstream: https://github.com/jryang2026-code/MenuBarHome
- Pinned revision: `1478ef1170a21e420c59ec1f9277f97c5c8c3518`
- Source: `Vendor/MijiaCore/Sources/MijiaCore/`
- License: [Vendor/MijiaCore/LICENSE](Vendor/MijiaCore/LICENSE)
- Packaging: a local Swift package exposes only the upstream MijiaCore target. The original sources and bundled resources are preserved.

MijiaCore has no external SwiftPM package dependencies. MIT permits redistribution under the preserved copyright and license notices.

## Research references

The following projects informed compatibility or architectural evaluation. Mi Light does not bundle their source code or runtime.

| Project | License | Reference |
| --- | --- | --- |
| [MijiaLAN](https://github.com/iPocket-APP/MijiaLAN) | MIT | Native LAN transport and bridge architecture |
| [MiBar](https://github.com/extrastu/MiBar) | MIT | Screen light UI concepts |
| [hass-xiaomi-miot](https://github.com/al-one/hass-xiaomi-miot) | Apache-2.0 | MIoT capability and compatibility research |
| [mihome-ctl](https://github.com/daviddwlee84/mihome-ctl) | MIT | Cloud property testing and device discovery |

The public project [MiHome Mac](https://github.com/Reign9201/mihome-mac), licensed under GPL-3.0, was evaluated as a functional reference only. No source from it or from Xiaomi's [official Home Assistant integration](https://github.com/XiaoMi/ha_xiaomi_home) is included. The latter has a separate, purpose-restricted license.

## Third-party service rights

The MIT license for source code does not grant authorization to access or redistribute third-party cloud interfaces. Mi Light implements device interaction from MIoT specifications and uses a community implementation of the unofficial Xiaomi cloud client API. Users should review the applicable [Xiaomi Home software license and service agreement](https://g.home.mi.com/views/user-terms.html?locale=zh-CN&type=userLicense), including its restrictions on unauthorized third-party compatible clients.

MIoT device specifications and Xiaomi Home APIs are fetched from their respective remote services. Access may change according to the service and region. The project does not claim ownership of those services or specifications.
