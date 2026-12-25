packer {
  required_plugins {
    amazon = {
      version = ">= 1.2.8"
      source  = "github.com/hashicorp/amazon"
    }
  }
}

variable "arch" {
  type        = string
  default     = "arm64"
  description = "CPU architecture of the image: arm64 or x86_64."

  validation {
    condition     = contains(["arm64", "x86_64"], var.arch)
    error_message = "The arch value must be arm64 or x86_64."
  }
}

variable "golang_version" {
  type = string
}

variable "python_version" {
  type = string
}

variable "nvm_version" {
  type = string
}

variable "zig_version" {
  type = string
}

variable "cuda_version" {
  type        = string
  description = "CUDA toolkit version as used in the apt package name, e.g. 12-6."
}

variable "nvidia_driver_version" {
  type        = string
  description = "NVIDIA open kernel module driver branch, e.g. 580."
}

variable "source_image_name" {
  type        = map(string)
  description = "Base AMI name pattern per architecture. The most recent match is used."
}

variable "source_image_owner" {
  type = string
}

variable "ssh_username" {
  type = string
}

variable "instance_type" {
  type        = map(string)
  description = "Builder instance type per architecture."
}

variable "region" {
  type = string
}

locals {
  // Each project names the same architecture differently
  arch_names = {
    arm64 = {
      go    = "arm64"
      linux = "aarch64"
      cuda  = "sbsa"
    }
    x86_64 = {
      go    = "amd64"
      linux = "x86_64"
      cuda  = "x86_64"
    }
  }

  go_arch    = local.arch_names[var.arch].go
  linux_arch = local.arch_names[var.arch].linux
  cuda_arch  = local.arch_names[var.arch].cuda
}

source "amazon-ebs" "ubuntu" {
  ami_name      = "awesome-devbox-${var.arch}-{{timestamp}}"
  instance_type = var.instance_type[var.arch]
  region        = var.region
  source_ami_filter {
    filters = {
      name                = var.source_image_name[var.arch]
      architecture        = var.arch
      root-device-type    = "ebs"
      virtualization-type = "hvm"
    }
    most_recent = true
    owners      = [var.source_image_owner]
  }
  launch_block_device_mappings {
    device_name = "/dev/sda1"
    encrypted   = true
    volume_size = 32
  }

  ssh_username = var.ssh_username
}

build {
  name = "awesome-devbox"
  sources = [
    "source.amazon-ebs.ubuntu"
  ]

  // Wait for cloud-init
  provisioner "shell" {
    inline = [
      "cloud-init status --wait"
    ]
  }

  // Update and upgrade the distro
  provisioner "shell" {
    inline = [
      "echo 'debconf debconf/frontend select Noninteractive' | sudo debconf-set-selections",
      "sudo apt update",
      "sudo apt upgrade -y -q",
      "sudo apt autoremove -y",
      <<EOT
      sudo apt install -y \
          build-essential gcc g++ \
          libssl-dev zlib1g-dev libbz2-dev libreadline-dev \
          libsqlite3-dev libncurses-dev xz-utils \
          tk-dev libffi-dev liblzma-dev openssl htop tree neofetch \
          ninja-build cmake moreutils netcat-openbsd mold ccache unzip
      EOT
    ]
  }

  // Install ZSH
  provisioner "file" {
    source      = "config-files/zshrc"
    destination = "$HOME/.zshrc"
  }

  provisioner "file" {
    source      = "config-files/p10k.zsh"
    destination = "$HOME/.p10k.zsh"
  }

  provisioner "shell" {
    inline = [
      "sudo apt update",
      "sudo apt install -y zsh",
      "sudo chsh -s $(which zsh) $USER",
      "touch $HOME/.zshrc",
      "wget https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh -O $HOME/ohmyzsh-install.sh",
      "sh $HOME/ohmyzsh-install.sh --keep-zshrc --unattended",
      "rm -f $HOME/ohmyzsh-install.sh",
      "git clone --depth=1 https://github.com/romkatv/powerlevel10k.git $${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/themes/powerlevel10k",
    ]
  }

  // Install VIM
  provisioner "file" {
    source      = "config-files/vimrc"
    destination = "$HOME/.vimrc"
  }

  provisioner "shell" {
    inline = [
      "sudo apt update",
      "sudo apt install -y vim",
      "curl -fLo ~/.vim/autoload/plug.vim --create-dirs https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim",

      // Load only the plugin list: the full vimrc calls coc.nvim, which is not installed yet,
      // and the resulting error prompt would hang the build
      "sed -n '/^call plug#begin/,/^call plug#end/p' $HOME/.vimrc > /tmp/plugins.vim",
      "timeout 300 vim -Es -u /tmp/plugins.vim -i NONE -c 'PlugInstall --sync' -c 'qa!' < /dev/null",
      "rm -f /tmp/plugins.vim",
      "test -f $HOME/.vim/plugged/coc.nvim/plugin/coc.vim",
    ]
  }

  // Install AWS CLI
  provisioner "shell" {
    inline = [
      "curl \"https://awscli.amazonaws.com/awscli-exe-linux-${local.linux_arch}.zip\" -o \"awscliv2.zip\"",
      "unzip awscliv2.zip",
      "sudo ./aws/install",
      "rm -rf awscliv2.zip aws",
    ]
  }

  // Install Golang
  provisioner "shell" {
    inline = [
      "wget https://go.dev/dl/go${var.golang_version}.linux-${local.go_arch}.tar.gz",
      "sudo tar -C /usr/local -xzf go${var.golang_version}.linux-${local.go_arch}.tar.gz",
      "rm go${var.golang_version}.linux-${local.go_arch}.tar.gz",
      "mkdir -p $HOME/go/bin",
      "echo '#Golang bin' >> ~/.zshrc",
      "echo 'export PATH=$PATH:/usr/local/go/bin:$HOME/go/bin' >> ~/.zshrc",
    ]
  }

  //Install Docker
  provisioner "shell" {
    inline = [
      "sudo apt-get update",
      "sudo apt-get install ca-certificates curl",
      "sudo install -m 0755 -d /etc/apt/keyrings",
      "sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc",
      "sudo chmod a+r /etc/apt/keyrings/docker.asc",
      <<EOT
        echo \
            "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu \
            $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
            sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
        EOT
      ,
      "sudo apt-get update",
      "sudo apt-get install docker-ce docker-ce-cli containerd.io docker-buildx-plugin -y",
      "sudo usermod -aG docker ubuntu",
    ]
  }

  // Install pyevn and python
  provisioner "shell" {
    inline = [
      "curl https://pyenv.run | zsh",
      "echo '#pyenv and python' >> ~/.zshrc",
      "echo 'export PYENV_ROOT=\"$HOME/.pyenv\"' >> $HOME/.zshrc",
      "echo '[[ -d $PYENV_ROOT/bin ]] && export PATH=\"$PYENV_ROOT/bin:$PATH\"' >> $HOME/.zshrc",
      "echo 'eval \"$(pyenv init -)\"' >> $HOME/.zshrc",
      "echo 'eval \"$(pyenv virtualenv-init -)\"' >> $HOME/.zshrc",

      "export PYENV_ROOT=$HOME/.pyenv",
      "export PATH=\"$PYENV_ROOT/bin:$PATH\"",
      "eval \"$(pyenv init -)\"",
      "eval \"$(pyenv virtualenv-init -)\"",
      "pyenv install ${var.python_version}",
      "pyenv virtualenv ${var.python_version} default",
      "pyenv global default",
      "pip install --upgrade pip",
      <<EOT
      pip install \
        requests aiohttp conan \
        pandas polars duckdb \
        cython matplotlib seaborn ipython jupyter \
        scikit-learn xgboost lightgbm catboost
      EOT
    ]
  }

  // Install nvm and nodejs
  provisioner "shell" {
    inline = [
      "git clone https://github.com/nvm-sh/nvm.git $HOME/.nvm",
      "cd $HOME/.nvm && git checkout v${var.nvm_version}",

      "echo '#NVM and Nodejs' >> ~/.zshrc",
      "echo 'export NVM_DIR=\"$HOME/.nvm\"' >> ~/.zshrc",
      "echo '[ -s \"$NVM_DIR/nvm.sh\" ] && \\. \"$NVM_DIR/nvm.sh\"' >> ~/.zshrc",
      "echo '[ -s \"$NVM_DIR/bash_completion\" ] && \\. \"$NVM_DIR/bash_completion\"' >> ~/.zshrc",

      "zsh -c 'source $HOME/.nvm/nvm.sh && nvm install --lts && nvm use --lts'",
    ]
  }

  // Install LLVM tools
  provisioner "shell" {
    inline = [
      "wget https://apt.llvm.org/llvm.sh -O $HOME/llvm.sh",
      "chmod +x $HOME/llvm.sh",
      "sudo $HOME/llvm.sh 17 all",
      "rm -f $HOME/llvm.sh",
      "echo '#LLVM' >> ~/.zshrc",
      "echo 'export PATH=/usr/lib/llvm-17/bin:$PATH' >> $HOME/.zshrc",
    ]
  }

  // Install Zig
  provisioner "file" {
    sources = [
      "zig-wrappers/zig-cc",
      "zig-wrappers/zig-cxx",
      "zig-wrappers/zig-lib",
      "zig-wrappers/zig-ranlib",
      "zig-wrappers/zig-objcopy",
      "zig-wrappers/zig-rc",
    ]
    destination = "$HOME/"
  }

  provisioner "shell" {
    inline = [
      "wget https://ziglang.org/download/${var.zig_version}/zig-linux-${local.linux_arch}-${var.zig_version}.tar.xz",
      "sudo tar -C /usr/local -xf zig-linux-${local.linux_arch}-${var.zig_version}.tar.xz",
      "rm -f zig-linux-${local.linux_arch}-${var.zig_version}.tar.xz",
      "chmod +x zig-*",
      "sudo mv zig-* /usr/local/bin",
      "echo '#Zig' >> $HOME/.zshrc",
      "echo 'export PATH=/usr/local/zig-linux-${local.linux_arch}-${var.zig_version}:$PATH' >> $HOME/.zshrc",
    ]
  }

  // Install Rust
  provisioner "shell" {
    inline = [
      "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | zsh -s -- -y",
      "echo '. \"$HOME/.cargo/env\"' >> $HOME/.zshrc",
      ". \"$HOME/.cargo/env\"",
      <<EOT
        RUSTFLAGS="-C link-arg=-fuse-ld=mold" \
        cargo install --locked \
            eza bat ripgrep fd-find du-dust \
            tokei cargo-expand cargo-edit \
            cargo-tree cargo-lambda tauri-cli maturin \
            cargo-watch cargo-make cargo-generate \
            cargo-modules cargo-asm cargo-bloat cargo-deb \
            cargo-zigbuild cargo-udeps \
            sccache
        EOT
    ]
  }

  // Install CUDA toolkit
  provisioner "shell" {
    inline = [
      "wget https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2404/${local.cuda_arch}/cuda-keyring_1.1-1_all.deb",
      "sudo dpkg -i cuda-keyring_1.1-1_all.deb",
      "rm -f cuda-keyring_1.1-1_all.deb",
      "sudo apt-get update",
      "sudo apt-get install -y cuda-toolkit-${var.cuda_version}",
      "sudo apt-get install -y nvidia-open-${var.nvidia_driver_version}",

      "echo '#CUDA Toolkit' >> ~/.zshrc",
      "echo 'export PATH=/usr/local/cuda/bin:$PATH' >> $HOME/.zshrc",
    ]
  }

  // Convinient aliases
  provisioner "shell" {
    inline = [
      "echo '#Convinient aliases' >> ~/.zshrc",
      "echo 'alias ls=\"ls -lh --color=auto\"' >> $HOME/.zshrc",
      "echo 'alias search=\"grep -HnIire --color=auto\"' >> $HOME/.zshrc",
    ]
  }
}
