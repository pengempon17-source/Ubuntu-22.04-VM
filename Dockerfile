FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive
ENV HOSTNAME=Nobita

# 1. Install QEMU & Tools
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    wget \
    qemu-system-x86 \
    qemu-utils \
    cloud-image-utils \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /vm/ubuntu22

# 2. Download Ubuntu Cloud Image
RUN wget https://cloud-images.ubuntu.com/jammy/current/jammy-server-cloudimg-amd64.img \
    -O /vm/ubuntu22/ubuntu22.qcow2

# 3. Cloud-Init Config (User & SSH)
RUN cat <<EOF > /vm/ubuntu22/user-data
#cloud-config
ssh_pwauth: true
disable_root: false

chpasswd:
  list: |
    root:root
  expire: false

# Ini wajib supaya SSH root tidak diblokir oleh sistem
runcmd:
  - sed -i 's/^#PermitRootLogin.*/PermitRootLogin yes/' /etc/ssh/sshd_config
  - systemctl restart ssh
  # --- Auto Install Tailscale ---
  - curl -fsSL https://tailscale.com/install.sh | sh
  # Ganti YOUR_AUTH_KEY dengan Auth Key dari dashboard Tailscale jika ingin auto-login
  - tailscale up --auth-key tskey-auth-kijgpG6sM821CNTRL-qwqvgsaybDP9WfH8P6GZDPbAgNQ9G6Py
EOF

RUN cat <<EOF > /vm/ubuntu22/meta-data
instance-id: ubuntu22
local-hostname: ubuntu22
EOF

RUN cloud-localds /vm/ubuntu22/seed.iso \
    /vm/ubuntu22/user-data \
    /vm/ubuntu22/meta-data
    
# 4. Expose SSH Port (dari VM)
EXPOSE 2222

# 5. Startup Script dengan KVM & CPU Host
CMD bash -c "\
DISK_FREE_MB=\$(df -m /vm | awk 'NR==2 {print \$4}'); \
VM_DISK=\$((DISK_FREE_MB * 80 / 100)); \
qemu-img resize /vm/ubuntu22/ubuntu22.qcow2 \${VM_DISK}M; \
TOTAL_RAM=\$(awk '/MemTotal/ {print int(\$2/1024)}' /proc/meminfo); \
VM_RAM=\$((TOTAL_RAM*70/100)); \
CPU_CORES=\$(nproc); \
echo \"Running VM with KVM, CPU Host, \$VM_RAM MB RAM, and \$CPU_CORES Cores\"; \
qemu-system-x86_64 \
-m \${VM_RAM}M \
-smp \$CPU_CORES \
-cpu host \
-enable-kvm \
-drive file=/vm/ubuntu22/ubuntu22.qcow2,format=qcow2,if=virtio \
-drive file=/vm/ubuntu22/seed.iso,format=raw,if=virtio \
-net nic,model=virtio \
-net user,hostfwd=tcp::2222-:22 \
-nographic"
