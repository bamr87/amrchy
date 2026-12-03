# zer0-kernel

> zer0-kernel's direction is to become the ultimate open home for all things hobby operating-system kernels: data, tools, resources and transparency, with a freestanding C kernel taught from the boot sector up and reproducible under QEMU for everyone ([constitution](docs/constitution.md) §1).

From the boot sector up: a freestanding C kernel that boots under QEMU, then grows memory management, interrupts, a scheduler and a tiny shell.

**Status:** foundation (phase 1). Lives in [bamr87/amrchy](https://github.com/bamr87/amrchy) under `zer0-kernel/` since 2026-12-03. It was [bamr87/zer0-kernel](https://github.com/bamr87/zer0-kernel), now archived, whose full history came with it. Part of the [bamr87 fleet](https://github.com/bamr87/bamr87).

## Goals

- Multiboot2 kernel that boots in QEMU and prints to VGA/serial
- Interrupts, paging and a physical frame allocator
- Preemptive scheduler and a minimal shell

## Skills learned

- Freestanding C and linker scripts
- x86_64 boot, paging and interrupts
- Debugging with QEMU + GDB
- OS design fundamentals

## Fleet tie-in

Systems-depth companion to bashos and kvlite; the zer0 brand's lowest layer.

## Quick start

```bash
make                  # in this directory
make -C zer0-kernel   # from the root of bamr87/amrchy
```

## How it grows

The roadmap lives in [PRD.md](PRD.md) and [features/features.yml](features/features.yml) (ids `ZK-NNN`, most `status: planned`). Work arrives as pull requests to bamr87/amrchy that touch `zer0-kernel/`, and [bamr87/amrchy's issues](https://github.com/bamr87/amrchy/issues) hold the open work. `.github/workflows/zer0-kernel.yml` at the repository root builds the kernel on every such pull request. A human merges every PR. Rules: [docs/constitution.md](docs/constitution.md) · agent guide: [AGENTS.md](AGENTS.md).

## License

[MIT](LICENSE)
