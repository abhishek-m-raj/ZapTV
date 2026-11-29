<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/header/graph.svg?title=ZapTV&subtitle=Watch+IPTV+like+cable&logo=flutter&mode=dark&theme=violet" />
    <img src="https://shieldcn.dev/header/graph.svg?title=ZapTV&subtitle=Watch+IPTV+like+cable&logo=flutter&mode=light&theme=violet" alt="ZapTV" />
  </picture>
</p>

<p align="center">
  <a href="https://github.com/abhishek-m-raj/ZapTV"><img src="https://shieldcn.dev/github/stars/abhishek-m-raj/ZapTV.svg?variant=secondary&theme=violet" alt="GitHub Stars" /></a>
  <a href="https://github.com/abhishek-m-raj/ZapTV/actions"><img src="https://shieldcn.dev/github/ci/abhishek-m-raj/ZapTV.svg?variant=secondary&theme=violet&statusDot=true&workflow=Build%20and%20Release%20ZapTV%20%28Android%29" alt="CI Status" /></a>
  <a href="https://github.com/abhishek-m-raj/ZapTV/commits/main"><img src="https://shieldcn.dev/github/last-commit/abhishek-m-raj/ZapTV.svg?variant=secondary&theme=violet" alt="Last Commit" /></a>
  <a href="https://github.com/abhishek-m-raj/ZapTV"><img src="https://shieldcn.dev/github/license/abhishek-m-raj/ZapTV.svg?variant=branded&theme=violet" alt="MIT License" /></a>
</p>

---

## ✨ Features

- 📺 **Cable-like channel zapping** — instant switching, clean overlays, TV-first browsing.
- ⚡ **Embedded JioTV Go server** — bundled as `libjiotv_go` via Dart FFI, no separate server needed.
- 🔐 **JioTV authentication** — login via OTP directly inside the app.
- 🌐 **Multi-source support** — JioTV Go and open-source feeds like [iptv-org](https://github.com/iptv-org/iptv).
- 🎮 **TV & remote optimized** — full D-Pad navigation and touch support.

---

## 🛠️ Getting Started

### Prerequisites

- [Flutter SDK](https://flutter.dev/docs/get-started/install) (`^3.8.1` or later)
- [Go](https://go.dev/dl/) (`1.26` or compatible)
- [Android NDK](https://developer.android.com/ndk)

> 💡 **Note:** It's best to run ZapTV on an Android TV emulator or on a real Android TV device via wireless ADB.

### Build the Go Bridge

```bash
cd go_bridge
make all                        # all Android arch + Linux desktop
make android-arm64              # Android TV / 64-bit phones
make android-arm                # 32-bit devices
make linux-amd64               # Linux Desktop
cd ..
```

### Run

```bash
flutter pub get
flutter run
```

---

## 🙏 Acknowledgements

- **[JioTV Go](https://github.com/jiotv-go/jiotv_go)** — the Go core engine powering the live TV backend.
- **[iptv-org](https://github.com/iptv-org/iptv)** — public IPTV playlist collections.

---

## ⚠️ Disclaimer

This application is developed for educational and personal purposes only. ZapTV does not host, broadcast, or distribute any media content. All IPTV content is sourced from third-party providers and open-source playlists. Users are solely responsible for ensuring they have valid subscriptions and comply with the terms of service of their respective content providers.

---

## 📄 License

This project is licensed under the **MIT License**.
