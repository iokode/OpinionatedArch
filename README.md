# OpinionatedArch

OpinionatedArch is an Arch-based system for one physical person who wants multiple work contexts without maintaining a separate system configuration for each.

## Status

OpinionatedArch is in a very early stage, and not a finished general-purpose distribution.

How far along it is stays out of this file, because it moves: [What Is Built](state/000-what-is-built.md) says what the project has, and [Remaining](state/001-remaining.md) what it has not.

## Why It Exists

Arch decides almost nothing, and it offers no method for what comes after. A machine built on it is whatever its owner chose on whichever day they chose it, maintained by hand and from memory, differently each time.

It exists **to supply that method**: the choices Arch leaves to you are taken once and written down, and there is a way of working that keeps them true as the machine changes. What that buys is a machine you can still account for a year later.

It is also what makes work contexts affordable. Separating personal use from client work is what accounts are for, and on a hand-maintained machine every account is one more to configure and keep in step with the others. Under one method the configuration is already there, so a context costs an account and nothing else.

See [What is OpinionatedArch](docs/general/000-what-is-opinionatedarch.md) for more.

## Installation

### ISO Image

- Image: [https://oparch.iokode.dev/latest.iso](https://oparch.iokode.dev/latest.iso)
- Checksum: [https://oparch.iokode.dev/latest.sha256](https://oparch.iokode.dev/latest.sha256)

Both follow the current image, whichever it is. It carries everything an installation needs and starts the installer on its own.

### Install Script

From an Arch Linux live environment (releng) that already has a network, there is a second way in:

```sh
curl -fsSL https://oparch.iokode.dev/install.sh | bash
```

It fetches the installer with its dependencies and runs it.

### Installer

See [Installation Overview](docs/general/002-installation-overview.md) for what it asks and what it does, and [oparch-installer](docs/tools/installer/unattended/000-command.md) for the installer tool itself.

## Repository layout

```text
├── codebase/
│   ├── tools/
│   ├── tests/
│   ├── assets/
│   ├── packages/
│   └── archiso/
├── .claude/
├── .github/
├── .cloudflare/
├── docs/
└── state/
```

- `codebase/`: the code
  - `tools/`: one directory per tool, and the code they share
  - `tests/`: the end-to-end harness; the unit tests live with the code they test
  - `assets/`: managed project assets
  - `packages/`: the packages the project publishes, and what it takes to sign them
  - `archiso/`: the profiles images are built from
- `.claude/`: the rules agents follow when they work on the repository
- `.github/`: the workflows that build, publish and deploy all of it
- `.cloudflare/`: what the project runs at the edge of its own domain
- `docs/`: project documentation
- `state/`: where the project stands: what is built and what remains

Why the repository is laid out this way is [Repository Layout](docs/development/002-repository-layout.md).

## Documentation

Documentation lives in [`docs/`](docs/INDEX.md), organized by type. The [Index](docs/INDEX.md) lists every document; [Document Types](docs/README.md) defines what a document may be and the shape each type takes.

- [General](docs/general/) — what OpinionatedArch is and how it works
- [Decisions](docs/decisions/) — one decision per document, with its reasoning
- [Tools](docs/tools/) — one document per `oparch-` command, with the formats it defines
- [Development](docs/development/) — how the project itself is built and tested
- [Plans](docs/plans/) — work that is going to be done, and in what order

## Author

Created by [Ivan Montilla](https://x.com/montyclt).

## Thanks

To each of these people, without whom this project would not exist.

- [Antonio Sarosi](https://x.com/antoniosarosi)
- [David Heinemeier Hansson](https://x.com/dhh)
- [Javier Campos](https://x.com/javiercampos)
- [Juan María Hernández](https://x.com/gulnor)
- [Marta Noya](https://github.com/martouta)
- [Mertxe Pasamontes](https://x.com/mertxe)
- [Nate Gentile](https://x.com/nategentile7)
