# vuinputd

A Nix flake that builds [vuinputd](https://github.com/joleuger/vuinputd), a daemon that mediates `/dev/uinput` through CUSE so a containerised application can create virtual input devices without being given the host's real `/dev/uinput`. Each container gets its own view of the devices, so concurrent compositors cannot grab each other's gamepads or inject into the host's seat.

## Outputs

| Attribute           | What you get                         |
| ------------------- | ------------------------------------ |
| `packages.default`  | `bin/vuinputd`, the daemon.          |
| `packages.vuinputd` | The same package under its own name. |

```sh
nix build .#default
```

## Requirements and notes

- Linux only, on `x86_64-linux` and `aarch64-linux`: the daemon needs the kernel's `/dev/uinput` and FUSE/CUSE, which other systems do not provide.
- The output is the daemon binary alone. Upstream's udev rules and hwdb entries (the pieces that tag the devices the daemon creates and keep the host from consuming them) are not in it, so the host configuration has to supply them.
- The daemon runs on the host as root. The kernel must provide both `/dev/uinput` and FUSE/CUSE. Root is needed for the mounts and for the permissions on the device nodes the daemon creates. The containerised application sees a virtual `/dev/uinput` and needs nothing further.
- `--placement` decides where the runtime artifacts are created: the virtual input device nodes and the `/run/udev` data that libudev-based consumers such as a Wayland compositor read. Which mode fits depends on the container runtime in use.
- Device policies filter what a container may create. The policies apply at device creation, independently of the container runtime and of the placement mode.
- Mediation puts an extra userspace round trip between an application and the kernel for every event. Upstream measures it in tens of microseconds, small next to the rendering and network latency of a streamed session.
- Virtual pads behave like real ones. Force-feedback effects reach the device owner, and each axis keeps the range its creator declared, so analog triggers report their full travel instead of sitting at a fixed half-press.
- Upstream describes the project as a functional prototype rather than production-grade.

See [LICENSE.md](LICENSE.md) for licensing and copyright, and [NOTICE.md](NOTICE.md) for the terms of upstream and distributed artifacts.
