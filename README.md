# dev-ami

Packer template that builds `awesome-devbox`, an Ubuntu 24.04 AMI with a full
development toolchain preinstalled, for arm64 and x86_64.

## What's included

- **Shell and editor:** zsh (oh-my-zsh, powerlevel10k), vim (vim-plug)
- **Languages:** Go, Python (pyenv), Node.js LTS (nvm), Rust, Zig, LLVM 17
- **Tools:** Docker, AWS CLI, and Rust CLI tools such as ripgrep, bat, fd and eza
- **GPU:** CUDA toolkit and the NVIDIA open kernel module driver, which needs a
  Turing or newer GPU (so not P2 or P3 instances)

## Usage

Requires [Packer](https://developer.hashicorp.com/packer/install) and AWS
credentials allowed to launch EC2 instances and create AMIs.

```sh
make init                # install the Packer plugins (once)
make validate            # check the template
make build               # build the arm64 image
make build ARCH=x86_64   # build the x86_64 image
```

A build launches a billable EC2 instance and creates an encrypted 32 GB AMI named
`awesome-devbox-<arch>-<timestamp>`.

## Configuration

Tool versions, region, base images and builder instance types are set in
`variables.pkr.hcl`. The most recent matching Ubuntu image is used as the base.

Open vim and run `:PlugInstall` on first use to install the vim plugins.

## Layout

| Path | Purpose |
|---|---|
| `aws-ubuntu-devbox.pkr.hcl` | Packer template for both architectures |
| `variables.pkr.hcl` | Values for the template variables |
| `config-files/` | zsh, powerlevel10k and vim configuration |
| `zig-wrappers/` | Expose Zig subcommands as standalone tools, e.g. `zig-cc` |
