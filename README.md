# vpnbrowser

Run a hardened Firefox in a container whose only network path is a WireGuard VPN.

The browser container shares the network namespace of a WireGuard container, so all of its traffic goes through the tunnel. Firefox renders straight to your Wayland session and plays audio through your host's PulseAudio/PipeWire, so it feels like a native window.

## How it works

`docker-compose.yml` starts three services, in this order:

| Service      | Image                              | Role                                                                     |
|--------------|------------------------------------|--------------------------------------------------------------------------|
| `vpn`        | `ghcr.io/linuxserver/wireguard`    | Brings up the WireGuard tunnel from `vpn/wg0.conf`. Healthy once traffic is routed through `wg0`. |
| `killswitch` | `ghcr.io/linuxserver/wireguard`    | One-shot: installs the [kill switch](#kill-switch) firewall rules, then exits. |
| `browser`    | `ghcr.io/mtzanidakis/vpnbrowser`   | Alpine + Firefox, using `network_mode: service:vpn` (no network of its own). Starts only after the kill switch is in place. |

Firefox starts in a private window, with these settings locked in `browser/mozilla.cfg`:

- telemetry, data reporting and studies (Normandy) disabled
- `privacy.resistFingerprinting` with letterboxing
- Enhanced Tracking Protection set to Strict
- HTTPS-only mode
- Global Privacy Control sent instead of Do Not Track
- cross-site `Referer` trimmed to the origin
- WebRTC without host candidates, limited to the default route
- DNS always through the system resolver (the VPN's), never DNS over HTTPS
- no prefetching, speculative connections, search suggestions, connectivity checks or region lookups
- AI features disabled, geolocation requests blocked

## Requirements

- Linux with Docker and the Compose plugin (`docker compose`)
- A **Wayland** session (`WAYLAND_DISPLAY` and `XDG_RUNTIME_DIR` set). X11 is not supported.
- `/dev/dri` for GPU acceleration (Intel and Mesa VA-API drivers are included)
- PipeWire (with `pipewire-pulse`) or PulseAudio for sound (see [Audio](#audio))
- A WireGuard config from your VPN provider

## Quick start

```bash
git clone https://github.com/mtzanidakis/vpnbrowser.git
cd vpnbrowser

mkdir -p vpn
cp /path/to/your/wireguard.conf vpn/wg0.conf

./vpnbrowser.sh
```

Make sure `wg0.conf` has a `DNS =` line (VPN providers include one). Firefox resolves names through the system resolver, so without it DNS queries go to Docker's resolver on the host, outside the tunnel.

`vpnbrowser.sh` runs `docker compose up -d`, then waits. Press **Ctrl+C** to stop and remove both containers.

To run it from anywhere, symlink it into a directory on your `PATH`:

```bash
ln -s "$PWD/vpnbrowser.sh" ~/.local/bin/vpnbrowser
```

## Kill switch

Without a kill switch, a tunnel that drops (or never comes up) leaves the shared network namespace with its normal default route through the Docker bridge, and the browser would reach the internet with your real IP.

`vpn-killswitch.sh` runs once the tunnel is up and adds an `iptables`/`ip6tables` chain to the namespace that rejects every outgoing packet except:

- loopback
- traffic through `wg0`
- WireGuard's own encrypted packets to the peer endpoint

If the tunnel goes down later, the browser loses connectivity instead of leaking. If the tunnel never becomes healthy, the browser doesn't start at all. Restart with `vpnbrowser.sh` to reconnect.

## Audio

Firefox plays sound through the PulseAudio protocol. The container has only the client library (`libpulse`), no sound server. It connects to your host's server through the standard socket at `$XDG_RUNTIME_DIR/pulse/native`, which both PipeWire's `pipewire-pulse` and PulseAudio provide by default, so there is nothing to set up.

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

This mounts `./firefox-profile` as `~/.mozilla` in the container, so extensions you install and their settings are kept. Browsing data (history, cookies) still isn't kept, because Firefox always runs in a private window. Allow each extension to run in private windows.

Don't combine this with `shared/firefox-profile.tar`: the tarball would overwrite the persisted profile on every start.

## Sharing files

`./shared` is mounted at `/shared` in the container. Use it to move downloads and uploads between the host and the browser.

## Building the image locally

```bash
docker build -t ghcr.io/mtzanidakis/vpnbrowser browser/
```

Pushing a `v*.*.*` tag builds and publishes the image to GHCR through GitHub Actions.

## License

See [LICENSE](LICENSE).
