# Tool End-to-End Testing

The end-to-end tests of the tools install a machine from the debug image under QEMU, install on it the packages of the working tree that a case names, and run the tools as an operator would: as root, on a real disk layout, with real accounts, subvolumes and boot artifacts. What a tool did is then read off the machine.

This document describes their harness and the cases it runs. The end-to-end tests of the installation image, and how a guest is driven over its serial line, are [Image End-to-End Testing](006-end-to-end-testing.md); everything that document says about driving that console holds here too.

## The question this answers

Does a tool, installed as its package on a machine this project installed, do what its document says?

The unit suites answer which commands a tool decides to run, against recording doubles and with no privileges. A tool that creates a work context, takes a snapshot or rotates the secret of the encrypted container is not finished when its decisions are right: what it does to `useradd`, `btrfs`, `cryptsetup` and `/etc/fstab` on a machine is what an operator gets, and only a machine shows it.

## Why apart from the image's

The installation image carries the installer and what an installation puts on every machine, and none of the tools an operator installs afterwards. Those reach a machine from the project's repository, which the publish workflow fills from `master` before any image is built from them. A case about a tool therefore says nothing about whether an image is fit to publish, and run where the image is tested it would stop an image that is not at fault, after the package it is about had already been published.

What these cases are for is a branch before it is merged: the working tree's packages, on a machine like the ones they will be installed on. That is another image, another moment and another question, and so another suite.

## The medium it boots

The debug image, as [Trying a Working Tree](009-trying-a-working-tree.md) describes it, built from the working tree by the runner on every run. It carries `oparch-debug`, a repository of every package the working tree defines, listed ahead of every other repository, so the installation and every package a case names come from the working tree.

It is built rather than given by path because what is tested is the working tree, and an image built from another one would test that one instead.

The image's repository holds the working tree's packages and nothing else, so the installation takes everything else from the official repositories, over a network. Every guest of this suite has one.

## The machine

One machine is installed per run, with the answers in `codebase/tests/e2e/tools/share/config.yaml`: one work context, the shared secret and nothing optional, because the machine is the place the tools run and not what is tested. Before the live system powers off, the machine is given a copy of `oparch-debug`, listed first in its `pacman.conf` as `codebase/scripts/vm.sh` gives it, and its kernel is told to use the serial line as well, the way the image's harness tells it.

Each case runs on a disk of its own, a copy-on-write layer over the machine's, with a copy of the firmware variables that hold the machine's boot entry. Every case starts from the machine as it was installed, whatever an earlier case did, and none of them installs it again.

A case boots its disk, answers the passphrase with the shared secret, and logs the work context in on the serial line. Root's account is locked, as [Work Contexts and Accounts](../decisions/000-work-contexts-and-accounts.md) decides, so the harness takes root's shell from the work context with `sudo -i`, which asks for nothing. The packages the case names are then installed with `pacman -Syu`, and each is held to being the version `oparch-debug` carries before the case runs.

## The harness, the runner, and a case

**The harness**, `codebase/tests/e2e/tools/harness.sh`, is the wiring. It installs the machine, makes a case's disk over it, boots and logs in, installs the case's packages, and cleans up after itself. Driving a guest is `codebase/scripts/lib/guest.sh`, and installing a machine in one and booting its disk is `codebase/scripts/lib/machine.sh`, both shared with the image's harness. It contains no case and asserts nothing particular to one.

**The runner**, `codebase/tests/e2e/tools/run.sh`, is the command. It takes no image, builds the debug image, installs the machine, and runs each case it was given, or every case there is, each on its own disk, reporting which passed. A run with no case to run is refused before anything is built.

**A case** is a directory under `codebase/tests/e2e/tools/cases/` holding `case.sh`, which declares:

- **A title**, the sentence naming it.
- **The packages it is about**, `CASE_PACKAGES`, installed from `oparch-debug` before it runs. A case names at least one, because a case about no package is about no tool.
- **What it does**, `case_run`: it runs the tools in root's shell with `guest_check` and `guest_run`, and holds what is on the machine afterwards to what the tool's document says. A run the tool is meant to refuse is held with `harness_refuses` to the exit status and the message its document gives, and the case then checks that the machine is as it was.

A case whose subject is what happens at the next boot — a secret that changed, a unit that runs when the machine starts — calls `harness_restart` with the secret the machine now has. It powers the machine off and boots it again, and every boot has a transcript of its own.

## Shape of a run

1. Build the debug image from the working tree.
2. Install the machine from it, with a network and the answers in `share/`, give it `oparch-debug`, tell its kernel to use the serial line, and power the live system off.
3. For each case: make its disk over the machine's, boot it, answer the passphrase, log in and take root's shell, install the case's packages from `oparch-debug`, run the case, and throw its disk away.
4. Throw the image and the machine away, and keep the transcripts.

## Where it runs, and what it needs

By hand, on a machine running Arch, before a branch that changes a tool is merged. No workflow runs it.

What has to be installed is what building the debug image needs — `archiso`, `grub`, `jq`, `makepkg`, `repo-add` and `fakeroot`, and the BAML toolchain the tools are built with — and what the image's harness needs, as [Image End-to-End Testing](006-end-to-end-testing.md) lists it. The guests need a network, and `/dev/kvm` is what makes a run minutes rather than hours.

## What this cannot see

The interactive tools. A case drives the machine over its serial line, and a terminal interface writes only the cells that change, so what is on the screen cannot be read from what reaches the wire — the same reason an installation driven by hand is not tested, which [Remaining](../../state/001-remaining.md) carries. What an interactive tool does through its library is what the command-line tool over the same library does, and that is what a case reaches.
