# vpnbrowser

Run a hardened Firefox in a container whose only network path is a WireGuard VPN.

The browser container shares the network namespace of a WireGuard container, so all of its traffic goes through the tunnel. Firefox renders straight to your Wayland session and plays audio through your host's PulseAudio/PipeWire, so it feels like a native window.

## How it works

`docker-compose.yml` starts two services:

| Service   | Image                              | Role                                                                     |
|-----------|------------------------------------|--------------------------------------------------------------------------|
| `vpn`     | `ghcr.io/linuxserver/wireguard`    | Brings up the WireGuard tunnel from `vpn/wg0.conf`.                      |
| `browser` | `ghcr.io/mtzanidakis/vpnbrowser`   | Alpine + Firefox, using `network_mode: service:vpn` (no network of its own). |

Firefox starts in a private window, with these settings locked in `browser/mozilla.cfg`:

- telemetry and captive-portal checks disabled
- `privacy.resistFingerprinting` and tracking protection on
- `Referer` header not sent, Do Not Track sent
- WebRTC limited to the default route, so it doesn't leak your LAN IP

## Requirements

- Linux with Docker and the Compose plugin (`docker compose`)
- A **Wayland** session (`WAYLAND_DISPLAY` and `XDG_RUNTIME_DIR` set). X11 is not supported.
- `/dev/dri` for GPU acceleration (Intel and Mesa VA-API drivers are included)
- A PulseAudio-compatible socket at `/tmp/pulseaudio.socket` for audio (see [Audio](#audio))
- A WireGuard config from your VPN provider

## Quick start

```bash
git clone https://github.com/mtzanidakis/vpnbrowser.git
cd vpnbrowser

mkdir -p vpn
cp /path/to/your/wireguard.conf vpn/wg0.conf

./vpnbrowser.sh
```

`vpnbrowser.sh` runs `docker compose up -d`, then waits. Press **Ctrl+C** to stop and remove both containers.

To run it from anywhere, symlink it into a directory on your `PATH`:

```bash
ln -s "$PWD/vpnbrowser.sh" ~/.local/bin/vpnbrowser
```

## Audio

The browser connects to the host's sound server through `/tmp/pulseaudio.socket`. Create that socket on the host before starting (works with PulseAudio and PipeWire's `pipewire-pulse`):

```bash
pactl load-module module-native-protocol-unix socket=/tmp/pulseaudio.socket
```

## Firefox profile

By default every session starts from a clean profile and nothing is kept after exit.

### Import an existing profile

Create a tarball of an existing `.mozilla` directory and save it as `shared/firefox-profile.tar`:

```bash
tar -cf shared/firefox-profile.tar -C ~ .mozilla
```

It is extracted into the container's home directory on every start, so you always begin from the same snapshot.

### Keep the profile between sessions

```bash
mkdir firefox-profile
cp docker-compose.override.yml.persistent docker-compose.override.yml
```

This mounts `./firefox-profile` as `~/.mozilla` in the container. Don't combine this with `shared/firefox-profile.tar`: the tarball would overwrite the persisted profile on every start.

## Sharing files

`./shared` is mounted at `/shared` in the container. Use it to move downloads and uploads between the host and the browser.

## Building the image locally

```bash
docker build -t ghcr.io/mtzanidakis/vpnbrowser browser/
```

Pushing a `v*.*.*` tag builds and publishes the image to GHCR through GitHub Actions.

## License

See [LICENSE](LICENSE).
