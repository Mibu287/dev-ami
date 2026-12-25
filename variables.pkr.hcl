golang_version        = "1.27.5"
python_version        = "3.11"
nvm_version           = "0.39.7"
zig_version           = "0.13.0"
cuda_version          = "12-6"
nvidia_driver_version = "580"
region                = "ap-southeast-1"

source_image_name = {
  arm64  = "ubuntu/images/hvm-ssd*/ubuntu-noble-24.04-arm64-server-*"
  x86_64 = "ubuntu/images/hvm-ssd*/ubuntu-noble-24.04-amd64-server-*"
}
source_image_owner = "099720109477"
ssh_username       = "ubuntu"

instance_type = {
  arm64  = "c6g.12xlarge"
  x86_64 = "c6a.4xlarge"
}
