# PVE（Proxmox Virtual Environment）生产环境部署教程

## 目录
- [简介](#简介)
- [前期准备](#前期准备)
- [硬件要求](#硬件要求)
- [网络规划](#网络规划)
- [系统安装](#系统安装)
- [初始化配置](#初始化配置)
- [存储配置](#存储配置)
- [网络配置](#网络配置)
- [高可用集群配置](#高可用集群配置)
- [安全加固](#安全加固)
- [备份策略](#备份策略)
- [监控和维护](#监控和维护)
- [常见问题](#常见问题)

---

## 简介

Proxmox VE（PVE）是一个开源的服务器虚拟化管理平台，集成了KVM虚拟机和LXC容器，提供了强大的Web管理界面。本教程将指导您在生产环境中正确部署和配置PVE。

### 主要特性
- 基于Debian Linux
- 支持KVM虚拟机和LXC容器
- Web界面管理
- RESTful API
- 高可用集群支持
- 内置备份和恢复功能
- 支持多种存储类型

---

## 前期准备

### 1. 环境评估
- [ ] 确定虚拟化需求（虚拟机数量、资源需求）
- [ ] 评估现有硬件资源
- [ ] 规划网络拓扑
- [ ] 确定存储方案
- [ ] 制定备份策略

### 2. 所需材料
- PVE ISO镜像（从官网下载：https://www.proxmox.com/downloads）
- 可引导的USB驱动器（用于安装）
- 服务器管理网络访问（IPMI/iLO/iDRAC等）

### 3. 文档准备
- IP地址分配表
- 存储配置方案
- 网络拓扑图
- 虚拟机命名规范

---

## 硬件要求

### 最低配置（测试环境）
- CPU: 64位处理器，支持虚拟化（Intel VT-x 或 AMD-V）
- 内存: 4GB RAM
- 硬盘: 32GB 可用空间
- 网卡: 1块千兆网卡

### 推荐配置（生产环境）
- CPU: 多核64位处理器（至少8核）
- 内存: 64GB+ RAM（根据虚拟机需求）
- 硬盘: 
  - 系统盘: 2块SSD组RAID1（至少256GB）
  - 数据盘: 多块SSD/NVMe或HDD组RAID（根据性能需求）
- 网卡: 至少2块万兆网卡（用于冗余和不同网络）
- 电源: 冗余电源
- 远程管理: IPMI/iLO/iDRAC

### CPU虚拟化检查
```bash
# 检查CPU是否支持虚拟化
egrep -c '(vmx|svm)' /proc/cpuinfo
# 如果返回值大于0，表示支持虚拟化
```

---

## 网络规划

### 网络架构设计

#### 单节点网络方案
```
服务器
├── eth0 (管理网络) - 192.168.1.0/24
├── eth1 (虚拟机网络) - 10.0.0.0/24
└── vmbr0 (虚拟网桥) - 绑定到eth1
```

#### 集群网络方案
```
每个节点
├── eth0 (管理网络) - 192.168.1.0/24
├── eth1 (Corosync集群网络) - 192.168.100.0/24
├── eth2 (存储网络) - 192.168.200.0/24
└── eth3 (虚拟机网络) - 10.0.0.0/8
```

### 网络VLAN规划示例
| VLAN ID | 用途 | 网段 | 备注 |
|---------|------|------|------|
| 10 | 管理网络 | 192.168.10.0/24 | PVE管理界面访问 |
| 20 | 存储网络 | 192.168.20.0/24 | iSCSI/NFS等存储流量 |
| 30 | 集群网络 | 192.168.30.0/24 | Corosync心跳 |
| 100 | 生产VM网络 | 10.0.100.0/24 | 生产虚拟机 |
| 200 | 开发VM网络 | 10.0.200.0/24 | 开发测试虚拟机 |

---

## 系统安装

### 1. 准备安装介质

```bash
# Linux下制作启动盘
dd if=proxmox-ve_*.iso of=/dev/sdX bs=1M status=progress
```

Windows下可使用Rufus或Etcher工具。

### 2. BIOS设置

进入服务器BIOS，确保：
- 启用CPU虚拟化（Intel VT-x / AMD-V）
- 启用VT-d（如果需要PCIe直通）
- 设置从USB启动
- 配置RAID（如果使用硬件RAID）

### 3. 开始安装

1. **启动安装程序**
   - 选择 "Install Proxmox VE"

2. **接受许可协议**
   - 阅读并接受EULA

3. **选择目标硬盘**
   - 单盘安装：直接选择目标磁盘
   - RAID配置：
     - RAID0: 条带化，性能最佳，无冗余
     - RAID1: 镜像，推荐用于系统盘
     - RAID10: 镜像+条带，生产环境推荐
     - ZFS RAID-Z: 软件RAID，推荐配置

4. **地区和时区设置**
   - 国家: China
   - 时区: Asia/Shanghai
   - 键盘布局: en-us

5. **管理员密码和邮箱**
   - 设置root密码（强密码策略）
   - 输入管理员邮箱（用于接收系统通知）

6. **网络配置**
   - 管理接口: 选择主网卡（如eth0）
   - 主机名: pve01.yourdomain.com
   - IP地址: 192.168.1.10/24
   - 网关: 192.168.1.1
   - DNS: 8.8.8.8（或内网DNS）

7. **确认并安装**
   - 检查所有配置
   - 开始安装（约5-10分钟）

8. **重启系统**
   - 移除安装介质
   - 系统自动重启

### 4. 首次登录

安装完成后，通过浏览器访问：
```
https://192.168.1.10:8006
```

- 用户名: root
- 密码: （安装时设置的密码）

---

## 初始化配置

### 1. 更新软件源

```bash
# 备份原有源
cp /etc/apt/sources.list /etc/apt/sources.list.bak
cp /etc/apt/sources.list.d/pve-enterprise.list /etc/apt/sources.list.d/pve-enterprise.list.bak

# 禁用企业订阅源（如果没有订阅）
echo "# deb https://enterprise.proxmox.com/debian/pve bookworm pve-enterprise" > /etc/apt/sources.list.d/pve-enterprise.list

# 添加社区源
echo "deb http://download.proxmox.com/debian/pve bookworm pve-no-subscription" > /etc/apt/sources.list.d/pve-no-subscription.list

# 可选：使用国内镜像源（清华大学）
cat > /etc/apt/sources.list << EOF
deb https://mirrors.tuna.tsinghua.edu.cn/debian/ bookworm main contrib non-free non-free-firmware
deb https://mirrors.tuna.tsinghua.edu.cn/debian/ bookworm-updates main contrib non-free non-free-firmware
deb https://mirrors.tuna.tsinghua.edu.cn/debian/ bookworm-backports main contrib non-free non-free-firmware
deb https://mirrors.tuna.tsinghua.edu.cn/debian-security bookworm-security main contrib non-free non-free-firmware
EOF

# 更新系统
apt update && apt dist-upgrade -y
```

### 2. 移除订阅提示（可选）

```bash
# 备份原文件
cp /usr/share/javascript/proxmox-widget-toolkit/proxmoxlib.js /usr/share/javascript/proxmox-widget-toolkit/proxmoxlib.js.bak

# 修改文件
sed -i.bak "s/data.status !== 'Active'/false/g" /usr/share/javascript/proxmox-widget-toolkit/proxmoxlib.js

# 重启服务
systemctl restart pveproxy
```

### 3. 配置时间同步

```bash
# 安装chrony
apt install chrony -y

# 编辑配置文件
nano /etc/chrony/chrony.conf

# 添加NTP服务器（中国区）
server ntp.aliyun.com iburst
server ntp1.aliyun.com iburst
server ntp.tuna.tsinghua.edu.cn iburst

# 重启服务
systemctl restart chrony

# 检查同步状态
chronyc tracking
chronyc sources
```

### 4. 配置主机名解析

```bash
# 编辑hosts文件
nano /etc/hosts

# 添加本机和其他集群节点（如果有）
192.168.1.10  pve01.yourdomain.com  pve01
192.168.1.11  pve02.yourdomain.com  pve02
192.168.1.12  pve03.yourdomain.com  pve03
```

### 5. 优化系统参数

```bash
# 编辑sysctl配置
nano /etc/sysctl.d/99-pve-custom.conf

# 添加以下内容
# 网络优化
net.ipv4.ip_forward=1
net.ipv4.conf.all.send_redirects=0
net.ipv4.conf.default.send_redirects=0

# 提高文件句柄限制
fs.file-max=2097152
fs.nr_open=2097152

# 内存优化
vm.swappiness=10
vm.dirty_ratio=10
vm.dirty_background_ratio=5

# 应用配置
sysctl -p /etc/sysctl.d/99-pve-custom.conf
```

---

## 存储配置

### 存储类型选择

| 存储类型 | 用途 | 优点 | 缺点 |
|----------|------|------|------|
| local | 系统默认 | 简单，性能好 | 不能在线迁移 |
| local-lvm | LVM | 快照支持好 | 不能在线迁移 |
| NFS | 网络存储 | 支持在线迁移 | 性能依赖网络 |
| CIFS/SMB | Windows共享 | Windows集成好 | 性能较差 |
| iSCSI | SAN存储 | 性能好，企业级 | 配置复杂 |
| Ceph | 分布式存储 | 高可用，可扩展 | 至少需要3个节点 |
| ZFS | 本地高级存储 | 数据完整性好 | 内存消耗大 |

### 1. 配置本地LVM存储

```bash
# 查看磁盘
lsblk
fdisk -l

# 创建物理卷
pvcreate /dev/sdb

# 创建卷组
vgcreate vg-data /dev/sdb

# 创建LVM-thin池（用于虚拟机磁盘）
lvcreate -L 500G -T vg-data/vm-pool

# 在PVE Web界面添加存储
# Datacenter -> Storage -> Add -> LVM-Thin
```

### 2. 配置NFS存储

```bash
# 安装NFS客户端
apt install nfs-common -y

# 测试挂载
mkdir -p /mnt/nfs-test
mount -t nfs 192.168.1.100:/export/pve /mnt/nfs-test

# 在PVE Web界面添加NFS存储
# Datacenter -> Storage -> Add -> NFS
# - ID: nfs-storage
# - Server: 192.168.1.100
# - Export: /export/pve
# - Content: Disk image, ISO image, Container template, VZDump backup file
```

### 3. 配置ZFS存储（推荐生产环境）

```bash
# 安装ZFS工具（通常已预装）
apt install zfsutils-linux -y

# 创建ZFS池（RAID1示例）
zpool create -f -o ashift=12 tank mirror /dev/sdc /dev/sdd

# 创建数据集
zfs create tank/vms
zfs create tank/backups

# 设置压缩
zfs set compression=lz4 tank/vms
zfs set compression=gzip tank/backups

# 设置快照保留
zfs set snapdir=visible tank/vms

# 在PVE Web界面会自动识别ZFS存储
```

### 4. 配置Ceph存储（集群环境）

Ceph配置请参考独立文档：[Ceph集群配置指南](./Ceph配置指南.md)

---

## 网络配置

### 1. 基础网络配置

编辑网络配置文件：
```bash
nano /etc/network/interfaces
```

#### 单网卡配置（简单环境）
```bash
auto lo
iface lo inet loopback

# 管理网络
auto ens18
iface ens18 inet static
    address 192.168.1.10/24
    gateway 192.168.1.1

# 虚拟机网桥
auto vmbr0
iface vmbr0 inet static
    address 10.0.0.1/24
    bridge-ports ens19
    bridge-stp off
    bridge-fd 0
```

#### 多网卡配置（生产环境）
```bash
auto lo
iface lo inet loopback

# 管理网络
auto ens18
iface ens18 inet static
    address 192.168.1.10/24
    gateway 192.168.1.1

# 集群网络（Corosync）
auto ens19
iface ens19 inet static
    address 192.168.100.10/24

# 存储网络
auto ens20
iface ens20 inet static
    address 192.168.200.10/24

# 虚拟机网络桥接
auto vmbr0
iface vmbr0 inet static
    address 10.0.0.1/24
    bridge-ports ens21
    bridge-stp off
    bridge-fd 0
    bridge-vlan-aware yes
    bridge-vids 2-4094
```

### 2. 配置VLAN

```bash
# 创建VLAN aware bridge
auto vmbr0
iface vmbr0 inet manual
    bridge-ports ens21
    bridge-stp off
    bridge-fd 0
    bridge-vlan-aware yes
    bridge-vids 10-200

# 在虚拟机网卡配置时指定VLAN Tag
# 例如：vmbr0 with VLAN tag 100
```

### 3. 配置网卡绑定（Bond）

```bash
# 安装ifenslave
apt install ifenslave -y

# 配置Bond
auto bond0
iface bond0 inet manual
    bond-slaves ens21 ens22
    bond-miimon 100
    bond-mode 802.3ad  # LACP
    bond-xmit-hash-policy layer2+3

auto vmbr0
iface vmbr0 inet static
    address 10.0.0.1/24
    bridge-ports bond0
    bridge-stp off
    bridge-fd 0
```

Bond模式说明：
- **mode 0 (balance-rr)**: 轮询模式，提供负载均衡和容错
- **mode 1 (active-backup)**: 主备模式，只有一个slave工作
- **mode 2 (balance-xor)**: 异或模式
- **mode 3 (broadcast)**: 广播模式
- **mode 4 (802.3ad)**: LACP，需要交换机支持
- **mode 5 (balance-tlb)**: 发送负载均衡
- **mode 6 (balance-alb)**: 自适应负载均衡（推荐）

### 4. 应用网络配置

```bash
# 应用配置（会中断网络连接，建议通过IPMI操作）
ifreload -a

# 或重启网络服务
systemctl restart networking

# 检查配置
ip addr show
brctl show
```

---

## 高可用集群配置

### 前置条件
- 至少3个PVE节点（保证仲裁）
- 所有节点网络互通
- 共享存储（NFS、Ceph、iSCSI等）
- 独立的集群网络（推荐）

### 1. 创建集群（在第一个节点）

```bash
# 在pve01上创建集群
pvecm create cluster-prod

# 查看集群状态
pvecm status
```

### 2. 添加节点到集群

```bash
# 在pve02和pve03上执行
pvecm add 192.168.1.10

# 输入pve01的root密码
# 等待节点加入

# 在任意节点查看集群状态
pvecm status
pvecm nodes
```

### 3. 配置Corosync网络

```bash
# 编辑corosync配置
nano /etc/pve/corosync.conf

# 添加第二个环路（冗余心跳网络）
nodelist {
  node {
    name: pve01
    nodeid: 1
    quorum_votes: 1
    ring0_addr: 192.168.1.10
    ring1_addr: 192.168.100.10
  }
  node {
    name: pve02
    nodeid: 2
    quorum_votes: 1
    ring0_addr: 192.168.1.11
    ring1_addr: 192.168.100.11
  }
  node {
    name: pve03
    nodeid: 3
    quorum_votes: 1
    ring0_addr: 192.168.1.12
    ring1_addr: 192.168.100.12
  }
}

# 重启corosync
systemctl restart corosync
systemctl restart pve-cluster
```

### 4. 配置高可用（HA）

#### 创建HA组
Web界面操作：
1. Datacenter -> HA -> Groups -> Create
2. 设置组名、节点优先级

#### 添加虚拟机到HA
1. Datacenter -> HA -> Add
2. 选择虚拟机
3. 设置参数：
   - **Group**: 选择HA组
   - **Max. Restart**: 最大重启次数（默认1）
   - **Max. Relocate**: 最大迁移次数（默认1）
   - **State**: started（自动启动）

#### 命令行方式
```bash
# 添加VM到HA
ha-manager add vm:100 --state started --group ha-group1

# 查看HA资源
ha-manager status

# 删除HA资源
ha-manager remove vm:100
```

### 5. 测试高可用

```bash
# 模拟节点故障（关闭节点）
shutdown -h now

# 在其他节点观察
ha-manager status
# VM应该会在其他节点自动启动
```

---

## 安全加固

### 1. 修改SSH端口

```bash
# 编辑SSH配置
nano /etc/ssh/sshd_config

# 修改端口
Port 2222

# 禁用root密码登录（配置密钥后）
PermitRootLogin prohibit-password

# 重启SSH
systemctl restart sshd
```

### 2. 配置防火墙

```bash
# PVE内置防火墙配置
# Web界面: Datacenter -> Firewall

# 启用防火墙
# Datacenter -> Firewall -> Options -> Enable

# 创建规则
# Datacenter -> Firewall -> Add
# 允许管理端口：8006
# 允许SSH端口：2222
# 允许集群端口：5404-5405, 22, 3128

# 命令行查看规则
cat /etc/pve/firewall/cluster.fw
```

#### 推荐防火墙规则
```
[RULES]
# 管理访问
IN ACCEPT -p tcp -dport 8006 -source 192.168.1.0/24
IN ACCEPT -p tcp -dport 2222 -source 192.168.1.0/24

# 集群通信
IN ACCEPT -p udp -dport 5404:5405 -source 192.168.1.0/24
IN ACCEPT -p tcp -dport 22 -source 192.168.1.0/24

# Ceph（如果使用）
IN ACCEPT -p tcp -dport 6789 -source 192.168.200.0/24
IN ACCEPT -p tcp -dport 6800:7300 -source 192.168.200.0/24

# 拒绝其他
IN DROP
```

### 3. 配置双因素认证（2FA）

```bash
# 安装Google Authenticator
apt install libpam-google-authenticator -y

# 为root用户配置
google-authenticator

# 配置PAM
nano /etc/pam.d/common-auth
# 添加：auth required pam_google_authenticator.so

# 在Web界面启用
# Datacenter -> Permissions -> Two Factor
```

### 4. 配置证书（HTTPS）

```bash
# 使用Let's Encrypt
apt install python3-certbot -y

# 申请证书
certbot certonly --standalone -d pve01.yourdomain.com

# 配置PVE使用证书
pvesm set local --content iso,vztmpl,backup,rootdir

# 或者Web界面
# Node -> System -> Certificates -> Upload Custom Certificate
```

### 5. 定期安全审计

```bash
# 查看登录日志
last -n 20

# 查看失败登录
lastb -n 20

# 查看当前登录用户
w

# 检查定时任务
crontab -l
cat /etc/crontab

# 检查可疑进程
ps aux | grep -v "\["

# 检查网络连接
netstat -tulpn
```

---

## 备份策略

### 1. 虚拟机备份配置

#### Web界面配置
1. Datacenter -> Backup -> Add
2. 配置参数：
   - **Schedule**: 备份时间（如：每天02:00）
   - **Selection mode**: 选择要备份的VM
   - **Storage**: 备份存储位置
   - **Mode**: 
     - snapshot: 快照模式（推荐）
     - suspend: 暂停模式
     - stop: 停止模式
   - **Compression**: gzip/lzo/zstd
   - **Notification**: 邮件通知

#### 命令行备份
```bash
# 备份单个虚拟机
vzdump 100 --storage nfs-backup --mode snapshot --compress zstd

# 备份所有虚拟机
vzdump --all 1 --storage nfs-backup --mode snapshot

# 查看备份任务
vzdump --all 1 --dumpdir /var/lib/vz/dump
```

### 2. PBS（Proxmox Backup Server）集成

```bash
# 添加PBS存储
# Web界面: Datacenter -> Storage -> Add -> Proxmox Backup Server

# 配置参数
# - Server: pbs.yourdomain.com
# - Username: backup@pbs
# - Password: ********
# - Datastore: datastore1

# 创建备份任务使用PBS
# Datacenter -> Backup -> Add
# - Storage: 选择PBS存储
# - Mode: snapshot
```

### 3. 配置备份保留策略

```bash
# 编辑备份任务
# Keep: 保留备份数量
# - Last: 保留最近的备份数
# - Hourly: 保留每小时备份数
# - Daily: 保留每日备份数（推荐7）
# - Weekly: 保留每周备份数（推荐4）
# - Monthly: 保留每月备份数（推荐6）
# - Yearly: 保留每年备份数（推荐1）
```

### 4. 系统配置备份

```bash
# 备份PVE配置
tar czf /root/pve-config-$(date +%Y%m%d).tar.gz /etc/pve /etc/network/interfaces /etc/hosts

# 定期备份脚本
cat > /root/backup-pve-config.sh << 'EOF'
#!/bin/bash
BACKUP_DIR="/mnt/backup/pve-configs"
DATE=$(date +%Y%m%d-%H%M%S)
HOSTNAME=$(hostname)

mkdir -p $BACKUP_DIR

tar czf $BACKUP_DIR/pve-config-$HOSTNAME-$DATE.tar.gz \
    /etc/pve \
    /etc/network/interfaces \
    /etc/hosts \
    /etc/resolv.conf \
    /etc/fstab \
    /etc/crontab

# 保留最近30天的备份
find $BACKUP_DIR -name "pve-config-*" -mtime +30 -delete
EOF

chmod +x /root/backup-pve-config.sh

# 添加到crontab
crontab -e
# 添加：0 3 * * * /root/backup-pve-config.sh
```

### 5. 恢复虚拟机

```bash
# 查看备份文件
ls -lh /mnt/backup/dump/

# 恢复虚拟机
qmrestore /mnt/backup/dump/vzdump-qemu-100-2024_11_03-02_00_00.vma.zst 100 --storage local-lvm

# 或通过Web界面
# Storage -> Backups -> 选择备份 -> Restore
```

---

## 监控和维护

### 1. 内置监控

PVE Web界面提供实时监控：
- **Summary**: CPU、内存、存储使用情况
- **Performance**: 历史性能图表
- **Tasks**: 任务执行日志
- **Logs**: 系统日志

### 2. 配置邮件告警

```bash
# 安装postfix
apt install postfix mailutils -y

# 配置为发送邮件
# 选择：Internet Site

# 配置SMTP（使用外部SMTP服务器）
nano /etc/postfix/main.cf

# 添加配置
relayhost = [smtp.example.com]:587
smtp_sasl_auth_enable = yes
smtp_sasl_password_maps = hash:/etc/postfix/sasl_passwd
smtp_sasl_security_options = noanonymous
smtp_tls_security_level = encrypt

# 创建认证文件
nano /etc/postfix/sasl_passwd
[smtp.example.com]:587 username@example.com:password

# 生成db文件
postmap /etc/postfix/sasl_passwd
chmod 600 /etc/postfix/sasl_passwd*

# 重启postfix
systemctl restart postfix

# 测试邮件
echo "Test email from PVE" | mail -s "Test" admin@example.com

# 配置PVE邮件通知
# Datacenter -> Options -> Email from address
```

### 3. 集成Prometheus + Grafana

```bash
# 在PVE节点安装prometheus exporter
wget https://github.com/prometheus-pve/prometheus-pve-exporter/releases/download/v1.3.1/prometheus-pve-exporter_1.3.1_all.deb
dpkg -i prometheus-pve-exporter_1.3.1_all.deb

# 配置exporter
nano /etc/prometheus-pve-exporter/pve.yml

# 重启服务
systemctl restart prometheus-pve-exporter

# 在Prometheus服务器添加target
# 在Grafana导入PVE仪表板
```

### 4. 日常维护检查清单

#### 每日检查
- [ ] 检查所有虚拟机运行状态
- [ ] 查看系统负载（CPU、内存、磁盘）
- [ ] 检查备份任务是否成功
- [ ] 查看系统日志是否有错误

#### 每周检查
- [ ] 检查磁盘空间使用情况
- [ ] 验证备份文件完整性
- [ ] 查看安全日志
- [ ] 检查集群健康状态

#### 每月检查
- [ ] 更新系统补丁
- [ ] 审查用户权限
- [ ] 清理旧的备份文件
- [ ] 测试灾难恢复流程
- [ ] 检查硬件健康状态（SMART）

### 5. 性能优化

```bash
# 查看系统性能
pvesh get /nodes/pve01/status

# 查看VM性能
qm status 100
qm config 100

# 优化VM性能参数
# - CPU type: host（使用物理CPU全部特性）
# - Machine: q35（现代机器类型）
# - BIOS: OVMF (UEFI)（支持安全启动）
# - Disk: VirtIO SCSI（最佳性能）
# - Network: VirtIO（最佳性能）
# - Memory: Ballooning启用（动态内存）

# 启用Huge Pages（大内存VM）
nano /etc/default/grub
# 添加：GRUB_CMDLINE_LINUX="hugepagesz=2M hugepages=10240"
update-grub
reboot
```

### 6. 监控脚本示例

```bash
# 创建监控脚本
cat > /root/pve-monitor.sh << 'EOF'
#!/bin/bash
# PVE系统监控脚本

EMAIL="admin@example.com"
HOSTNAME=$(hostname)

# 检查磁盘空间
DISK_USAGE=$(df -h / | awk 'NR==2 {print $5}' | sed 's/%//')
if [ $DISK_USAGE -gt 90 ]; then
    echo "警告: $HOSTNAME 磁盘使用率超过90%: $DISK_USAGE%" | mail -s "PVE磁盘告警" $EMAIL
fi

# 检查内存使用
MEM_USAGE=$(free | grep Mem | awk '{print int($3/$2 * 100)}')
if [ $MEM_USAGE -gt 90 ]; then
    echo "警告: $HOSTNAME 内存使用率超过90%: $MEM_USAGE%" | mail -s "PVE内存告警" $EMAIL
fi

# 检查集群状态
if ! pvecm status &>/dev/null; then
    echo "警告: $HOSTNAME 集群状态异常" | mail -s "PVE集群告警" $EMAIL
fi

# 检查VM状态
for vmid in $(qm list | awk 'NR>1 {print $1}'); do
    status=$(qm status $vmid | awk '{print $2}')
    if [ "$status" != "running" ]; then
        echo "警告: VM $vmid 状态异常: $status" | mail -s "PVE VM告警" $EMAIL
    fi
done
EOF

chmod +x /root/pve-monitor.sh

# 添加到crontab（每小时执行）
crontab -e
# 添加：0 * * * * /root/pve-monitor.sh
```

---

## 常见问题

### 1. 无法访问Web界面

**症状**: 浏览器无法打开 https://IP:8006

**解决方案**:
```bash
# 检查pveproxy服务状态
systemctl status pveproxy

# 重启服务
systemctl restart pveproxy

# 检查防火墙
iptables -L -n | grep 8006

# 检查端口监听
netstat -tulpn | grep 8006
```

### 2. 集群节点离线

**症状**: 集群中某个节点显示为离线

**解决方案**:
```bash
# 在离线节点检查网络
ping -c 3 192.168.1.10

# 检查corosync服务
systemctl status corosync
systemctl status pve-cluster

# 查看corosync日志
journalctl -u corosync -n 50

# 重启集群服务
systemctl restart corosync
systemctl restart pve-cluster
```

### 3. 存储空间不足

**症状**: 虚拟机无法启动或创建

**解决方案**:
```bash
# 查看存储使用情况
df -h
pvesm status

# 清理旧的备份
find /var/lib/vz/dump -name "vzdump-*.vma.zst" -mtime +30 -delete

# 清理未使用的磁盘
qm list
# 检查orphaned disks
find /var/lib/vz/images -type f

# 扩展LVM
lvextend -L +100G /dev/pve/data
```

### 4. 虚拟机性能差

**症状**: VM响应缓慢

**解决方案**:
```bash
# 检查宿主机资源
top
iostat -x 1

# 检查VM配置
qm config <vmid>

# 优化建议：
# 1. 使用VirtIO驱动
# 2. 启用CPU host模式
# 3. 使用SSD存储
# 4. 增加CPU核心/内存
# 5. 启用Huge Pages

# 实时监控VM
qm monitor <vmid>
```

### 5. 备份失败

**症状**: 备份任务执行失败

**解决方案**:
```bash
# 查看备份日志
cat /var/log/vzdump.log

# 检查存储空间
df -h /mnt/backup

# 手动执行备份测试
vzdump 100 --storage local --mode snapshot

# 常见原因：
# - 存储空间不足
# - VM正在运行intensive I/O
# - QEMU guest agent未安装
# - 权限问题
```

### 6. 网络不通

**症状**: VM无法连接网络

**解决方案**:
```bash
# 检查网桥配置
brctl show
ip addr show vmbr0

# 检查VM网卡配置
qm config <vmid> | grep net

# 检查VM内部网络
# 在VM中执行：
ip addr
ip route

# 重启网络服务
systemctl restart networking

# 检查防火墙
iptables -L -n -v
```

### 7. 证书过期

**症状**: 浏览器提示证书无效

**解决方案**:
```bash
# 重新生成自签名证书
pvecm updatecerts

# 或使用Let's Encrypt
certbot renew

# 重启pveproxy
systemctl restart pveproxy
```

### 8. Corosync配置损坏

**症状**: 集群无法通信

**解决方案**:
```bash
# 备份配置
cp /etc/pve/corosync.conf /root/corosync.conf.backup

# 从其他正常节点复制配置
scp pve01:/etc/pve/corosync.conf /etc/pve/corosync.conf

# 或手动编辑修复
nano /etc/pve/corosync.conf

# 重启服务
systemctl restart corosync pve-cluster
```

### 9. VM无法迁移

**症状**: 在线迁移失败

**解决方案**:
```bash
# 检查共享存储
pvesm status

# 检查SSH连接
ssh pve02 'echo OK'

# 检查迁移网络
ping -c 3 192.168.1.11

# 查看迁移日志
journalctl -u pve-cluster -n 50

# 使用离线迁移
qm migrate <vmid> <target-node> --online 0
```

### 10. 更新后无法启动

**症状**: 系统更新后无法启动

**解决方案**:
```bash
# 启动时选择之前的内核版本

# 系统启动后检查
dmesg | grep -i error

# 回退内核
apt list --installed | grep pve-kernel
apt install pve-kernel-<old-version>

# 设置默认内核
grub-reboot <old-kernel>
update-grub
```

---

## 附录

### A. 常用命令速查

```bash
# 虚拟机管理
qm list                          # 列出所有VM
qm start <vmid>                  # 启动VM
qm stop <vmid>                   # 停止VM
qm shutdown <vmid>               # 关闭VM
qm reset <vmid>                  # 重置VM
qm migrate <vmid> <target>       # 迁移VM
qm clone <vmid> <newid>          # 克隆VM

# 容器管理
pct list                         # 列出所有容器
pct start <ctid>                 # 启动容器
pct stop <ctid>                  # 停止容器
pct enter <ctid>                 # 进入容器

# 集群管理
pvecm status                     # 集群状态
pvecm nodes                      # 集群节点
pvecm expected 1                 # 设置期望投票数（维护模式）

# 存储管理
pvesm status                     # 存储状态
pvesm list <storage>             # 列出存储内容
pvesm alloc <storage> <vmid>     # 分配磁盘

# 网络管理
brctl show                       # 显示网桥
ip link show                     # 显示网络接口

# 备份管理
vzdump --all 1                   # 备份所有VM
qmrestore <archive> <vmid>       # 恢复VM

# HA管理
ha-manager status                # HA状态
ha-manager add vm:<vmid>         # 添加HA资源
```

### B. 性能调优参数

```bash
# VM CPU配置
cpu: host
cores: 4
sockets: 1
numa: 1

# VM内存配置（单位MB）
memory: 8192
balloon: 1
hugepages: 2048

# VM磁盘配置
scsi0: local-lvm:vm-100-disk-0,size=100G,cache=writeback,discard=on,iothread=1

# VM网络配置
net0: virtio=XX:XX:XX:XX:XX:XX,bridge=vmbr0,firewall=1
```

### C. 资源链接

- **官方文档**: https://pve.proxmox.com/pve-docs/
- **社区论坛**: https://forum.proxmox.com/
- **Wiki**: https://pve.proxmox.com/wiki/
- **GitHub**: https://github.com/proxmox
- **订阅服务**: https://www.proxmox.com/proxmox-ve/pricing

### D. 推荐工具

- **Proxmox Backup Server**: 企业级备份解决方案
- **Proxmox Mail Gateway**: 邮件网关
- **Terraform Provider**: 基础设施即代码
- **Ansible Role**: 自动化部署
- **API客户端**: Python/Go/JavaScript SDK

---

## 总结

本教程涵盖了PVE在生产环境中的完整部署流程，包括：
- ✅ 硬件选型和网络规划
- ✅ 系统安装和初始化配置
- ✅ 存储和网络配置
- ✅ 高可用集群部署
- ✅ 安全加固措施
- ✅ 备份和恢复策略
- ✅ 监控和日常维护
- ✅ 常见问题排查

### 下一步行动

1. 根据实际需求定制配置
2. 建立标准化操作流程
3. 制定灾难恢复计划
4. 定期进行安全审计
5. 持续优化性能

### 支持

如有问题，欢迎通过以下方式获取支持：
- 提交Issue到项目仓库
- 访问Proxmox官方论坛
- 联系技术支持团队

---

**文档版本**: v1.0
**最后更新**: 2024年11月3日
**维护者**: [Your Name]
**许可证**: MIT License
