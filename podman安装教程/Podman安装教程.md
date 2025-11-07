# Podman 安装教程

## 目录
- [简介](#简介)
- [系统要求](#系统要求)
- [Linux 系统安装](#linux-系统安装)
  - [Ubuntu/Debian](#ubuntudebian)
  - [CentOS/RHEL/Fedora](#centosrhelfedora)
  - [SUSE/openSUSE](#suseopensuse)
- [Windows 系统安装](#windows-系统安装)
- [macOS 系统安装](#macos-系统安装)
- [验证安装](#验证安装)
- [基本配置](#基本配置)
- [常见问题](#常见问题)

---

## 简介

Podman 是一个开源的容器管理工具,用于开发、管理和运行 OCI 容器。与 Docker 不同,Podman 不需要守护进程,可以直接运行容器,并且支持无根(rootless)容器模式,提供更好的安全性。

**主要特点:**
- 无需守护进程(Daemonless)
- 兼容 Docker 命令行接口
- 支持无根容器运行
- 原生支持 Kubernetes YAML
- 更好的安全性和隔离性

---

## 系统要求

### 最低配置要求
- **CPU**: 2核心或更多
- **内存**: 2GB RAM (推荐 4GB 或更多)
- **磁盘空间**: 20GB 可用空间
- **操作系统**: 
  - Linux: Kernel 4.18+ (推荐 5.x)
  - Windows: Windows 10/11 或 Windows Server 2019+
  - macOS: macOS 11.0 (Big Sur) 或更高版本

---

## Linux 系统安装

### Ubuntu/Debian

#### Ubuntu 20.10 及更高版本

```bash
# 更新软件包索引
sudo apt-get update

# 安装 Podman
sudo apt-get install -y podman

# 验证安装
podman --version
```

#### Ubuntu 20.04 LTS

Ubuntu 20.04 需要添加官方 PPA 源:

```bash
# 更新软件包索引
sudo apt-get update

# 安装依赖包
sudo apt-get install -y software-properties-common

# 添加 Podman PPA 源
sudo add-apt-repository -y ppa:projectatomic/ppa

# 更新索引
sudo apt-get update

# 安装 Podman
sudo apt-get install -y podman

# 验证安装
podman --version
```

#### Debian 11 (Bullseye) 及更高版本

```bash
# 更新软件包索引
sudo apt-get update

# 安装 Podman
sudo apt-get install -y podman

# 验证安装
podman --version
```

---

### CentOS/RHEL/Fedora

#### Fedora (最新版本)

```bash
# 安装 Podman
sudo dnf install -y podman

# 验证安装
podman --version
```

#### CentOS 8 / RHEL 8 及更高版本

```bash
# 安装 Podman
sudo dnf install -y podman

# 验证安装
podman --version
```

#### CentOS 7 / RHEL 7

CentOS 7 需要启用额外的仓库:

```bash
# 安装 EPEL 仓库
sudo yum install -y epel-release

# 添加 Podman 仓库
sudo curl -L -o /etc/yum.repos.d/devel:kubic:libcontainers:stable.repo \
  https://download.opensuse.org/repositories/devel:/kubic:/libcontainers:/stable/CentOS_7/devel:kubic:libcontainers:stable.repo

# 安装 Podman
sudo yum install -y podman

# 验证安装
podman --version
```

---

### SUSE/openSUSE

#### openSUSE Tumbleweed

```bash
# 安装 Podman
sudo zypper install -y podman

# 验证安装
podman --version
```

#### openSUSE Leap 15.x

```bash
# 添加容器仓库
sudo zypper addrepo https://download.opensuse.org/repositories/devel:/kubic:/libcontainers:/stable/openSUSE_Leap_15.4/devel:kubic:libcontainers:stable.repo

# 刷新仓库
sudo zypper refresh

# 安装 Podman
sudo zypper install -y podman

# 验证安装
podman --version
```

---

## Windows 系统安装

### 使用 WSL2 (推荐方式)

这是在 Windows 上运行 Podman 的推荐方式。

#### 步骤 1: 启用 WSL2

```powershell
# 以管理员身份运行 PowerShell

# 启用 WSL
dism.exe /online /enable-feature /featurename:Microsoft-Windows-Subsystem-Linux /all /norestart

# 启用虚拟机平台
dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart

# 重启计算机
```

重启后,继续:

```powershell
# 设置 WSL2 为默认版本
wsl --set-default-version 2

# 安装 Ubuntu (或其他 Linux 发行版)
wsl --install -d Ubuntu-22.04
```

#### 步骤 2: 在 WSL2 中安装 Podman

进入 WSL2 Ubuntu 环境:

```bash
# 更新软件包
sudo apt-get update

# 安装 Podman
sudo apt-get install -y podman

# 验证安装
podman --version
```

### 使用 Podman Desktop (GUI 工具)

#### 步骤 1: 下载 Podman Desktop

访问官方网站下载: https://podman-desktop.io/downloads

或直接下载最新版本:
```
https://github.com/containers/podman-desktop/releases
```

#### 步骤 2: 安装

1. 下载 `.exe` 安装程序
2. 双击运行安装程序
3. 按照向导完成安装
4. 启动 Podman Desktop

Podman Desktop 会自动配置 WSL2 环境和 Podman。

---

## macOS 系统安装

### 使用 Homebrew (推荐)

```bash
# 安装 Homebrew (如果尚未安装)
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# 安装 Podman
brew install podman

# 验证安装
podman --version
```

### 初始化 Podman 虚拟机

macOS 上的 Podman 需要运行在虚拟机中:

```bash
# 初始化 Podman 虚拟机
podman machine init

# 启动虚拟机
podman machine start

# 查看虚拟机状态
podman machine list

# 验证 Podman 是否正常工作
podman run hello-world
```

### 使用 Podman Desktop

1. 访问 https://podman-desktop.io/downloads
2. 下载 macOS 版本的 `.dmg` 文件
3. 打开 `.dmg` 文件并将应用拖到 Applications 文件夹
4. 启动 Podman Desktop

---

## 验证安装

### 检查版本

```bash
podman --version
```

预期输出类似:
```
podman version 4.x.x
```

### 运行测试容器

```bash
# 运行 hello-world 容器
podman run hello-world
```

成功输出示例:
```
Trying to pull docker.io/library/hello-world:latest...
Getting image source signatures
Copying blob ...
Writing manifest to image destination
Storing signatures

Hello from Docker!
This message shows that your installation appears to be working correctly.
```

### 检查系统信息

```bash
# 查看 Podman 系统信息
podman info

# 查看 Podman 版本详情
podman version
```

---

## 基本配置

### 配置无根(Rootless)模式

Podman 的一大优势是支持无根容器,无需 root 权限即可运行容器。

#### 配置用户命名空间 (Linux)

```bash
# 检查当前用户的 subuid 和 subgid
cat /etc/subuid
cat /etc/subgid

# 如果没有配置,添加配置(需要 root 权限)
sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 $(whoami)

# 重新登录或重启以应用更改
```

### 配置镜像仓库

编辑 Podman 镜像仓库配置:

```bash
# 编辑 registries.conf
sudo nano /etc/containers/registries.conf
```

添加或修改以下内容:

```ini
# 搜索镜像的仓库顺序
[registries.search]
registries = ['docker.io', 'quay.io']

# 配置镜像加速器(可选,以下为示例)
[[registry]]
prefix = "docker.io"
location = "docker.io"

[[registry.mirror]]
location = "https://your-mirror.com"  # 替换为你的镜像加速地址
```

### 配置存储驱动

编辑存储配置:

```bash
# 编辑 storage.conf
sudo nano /etc/containers/storage.conf
```

推荐配置:

```ini
[storage]
driver = "overlay"
runroot = "/run/containers/storage"
graphroot = "/var/lib/containers/storage"

[storage.options]
# 覆盖默认选项
additionalimagestores = []

[storage.options.overlay]
# 使用 overlay2
mount_program = "/usr/bin/fuse-overlayfs"
```

### Docker 兼容性配置

如果你习惯使用 Docker 命令,可以创建别名:

```bash
# 添加到 ~/.bashrc 或 ~/.zshrc
echo 'alias docker=podman' >> ~/.bashrc
source ~/.bashrc
```

或创建符号链接:

```bash
# 需要 root 权限
sudo ln -s /usr/bin/podman /usr/bin/docker
```

### 启用 Podman Socket (Docker API 兼容)

```bash
# 用户级别 socket
systemctl --user enable --now podman.socket

# 系统级别 socket (需要 root)
sudo systemctl enable --now podman.socket

# 验证 socket
curl -H "Content-Type: application/json" \
  --unix-socket /var/run/podman/podman.sock \
  http://localhost/_ping
```

---

## 常见问题

### 1. 端口绑定权限错误: "Permission denied" (bind 端口失败)

**问题**: 运行容器时绑定端口失败，出现 `System.Net.Sockets.SocketException (13): Permission denied` 错误。

**常见场景**: 
- 尝试绑定 1024 以下的特权端口（如 80、443、8080）
- 非 root 用户运行容器时绑定端口

**解决方案**:

#### 方案 1: 使用高于 1024 的端口（推荐）
```bash
# 将容器端口映射到高于 1024 的主机端口
podman run -d -p 8081:80 --name webserver nginx
# 或
podman run -d -p 3000:80 --name webserver nginx
```

#### 方案 2: 允许绑定特权端口（Linux）
```bash
# 临时允许当前用户绑定特权端口
echo 'net.ipv4.ip_unprivileged_port_start=80' | sudo tee -a /etc/sysctl.conf
sudo sysctl -p

# 或者只为当前会话设置
sudo sysctl net.ipv4.ip_unprivileged_port_start=80
```

#### 方案 3: 使用 sudo 运行（不推荐）
```bash
# 使用 root 权限运行
sudo podman run -d -p 80:80 --name webserver nginx
```

#### 方案 4: 配置端口转发规则（Linux）
```bash
# 使用 iptables 转发流量
sudo iptables -t nat -A PREROUTING -p tcp --dport 80 -j REDIRECT --to-port 8080

# 然后使用非特权端口运行容器
podman run -d -p 8080:80 --name webserver nginx
```

#### 方案 5: 检查并调整用户权限
```bash
# 确保用户在正确的组中
sudo usermod -aG podman $USER

# 重新登录使组权限生效
# 或运行: newgrp podman

# 检查当前用户的组
id $USER
```

#### 方案 6: 使用 --network=host 模式（谨慎使用）
```bash
# 容器直接使用主机网络栈（绕过端口映射）
# 注意：这会降低容器隔离性
podman run -d --network=host --name webserver nginx
```

**实际案例解决**:

**案例 1: ASP.NET Core 应用**
```bash
# 错误发生在 ASP.NET Core 应用启动时

# 1. 检查容器日志
podman logs -f container_id

# 2. 修改端口映射，避免使用特权端口
podman run -d -p 8081:80 -p 8443:443 your-image

# 3. 或配置应用使用非特权端口
podman run -d -e ASPNETCORE_URLS="http://*:5000" -p 5000:5000 your-image
```

**案例 2: 通用 Web 应用（如 autoytweb）**
```bash
# 原命令报错:
# podman run -d -p 8080:80 --name autoytweb ghcr.io/fistbaozi/autoytweb:latest

# 解决方案 1: 使用高端口（推荐）
podman stop autoytweb 2>/dev/null && podman rm autoytweb 2>/dev/null
podman run -d -p 8081:80 --name autoytweb ghcr.io/fistbaozi/autoytweb:latest
# 访问: http://localhost:8081

# 解决方案 2: 配置系统允许绑定低端口
echo 'net.ipv4.ip_unprivileged_port_start=80' | sudo tee -a /etc/sysctl.conf
sudo sysctl -p
podman run -d -p 8080:80 --name autoytweb ghcr.io/fistbaozi/autoytweb:latest

# 解决方案 3: 使用 root 运行
sudo podman run -d -p 8080:80 --name autoytweb ghcr.io/fistbaozi/autoytweb:latest
```

### 2. 一般权限错误: "permission denied"

**问题**: 运行 Podman 命令时出现一般权限错误。

**解决方案**:
```bash
# 确保用户在正确的组中
sudo usermod -aG podman $USER

# 或者使用无根模式
podman run --rm -it alpine sh
```

### 3. 网络连接问题

**问题**: 容器无法访问网络。

**解决方案**:
```bash
# 检查网络配置
podman network ls

# 重新创建默认网络
podman network rm podman
podman network create podman

# 使用 host 网络模式
podman run --network host ...
```

### 4. 存储空间不足

**问题**: `/var/lib/containers/storage` 空间不足。

**解决方案**:
```bash
# 清理未使用的镜像
podman image prune -a

# 清理未使用的容器
podman container prune

# 清理所有未使用的资源
podman system prune -a --volumes

# 修改存储位置
sudo nano /etc/containers/storage.conf
# 修改 graphroot = "/new/path/containers/storage"
```

### 5. 子 UID/GID 未配置

**问题**: 无根模式下出现 "subuid/subgid not configured" 错误。

**解决方案**:
```bash
# 添加子 UID 和子 GID 范围
sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 $USER

# 验证配置
grep $USER /etc/subuid /etc/subgid

# 重新登录
```

### 6. Windows WSL2 性能问题

**问题**: 在 WSL2 中 Podman 运行缓慢。

**解决方案**:
```bash
# 限制 WSL2 内存使用,创建 .wslconfig 文件
# 在 Windows 用户目录下创建: C:\Users\YourUsername\.wslconfig

[wsl2]
memory=4GB
processors=2
swap=2GB

# 重启 WSL2
# 在 PowerShell 中执行:
wsl --shutdown
```

### 7. macOS: "Cannot connect to Podman" 错误

**问题**: macOS 上无法连接到 Podman 机器。

**解决方案**:
```bash
# 检查虚拟机状态
podman machine list

# 重启虚拟机
podman machine stop
podman machine start

# 如果问题持续,重新初始化
podman machine rm
podman machine init
podman machine start
```

### 8. 镜像拉取速度慢

**问题**: 从 Docker Hub 拉取镜像很慢。

**解决方案**:
```bash
# 配置镜像加速器
sudo nano /etc/containers/registries.conf

# 添加国内镜像源(示例)
[[registry]]
prefix = "docker.io"
location = "docker.io"

[[registry.mirror]]
location = "https://docker.mirrors.ustc.edu.cn"

# 或使用其他镜像源
# location = "https://mirror.ccs.tencentyun.com"
# location = "https://registry.docker-cn.com"
```

### 9. Podman 与 SELinux 冲突

**问题**: 在启用 SELinux 的系统上容器无法访问卷。

**解决方案**:
```bash
# 使用 :Z 或 :z 标志挂载卷
podman run -v /host/path:/container/path:Z ...

# 或临时禁用 SELinux (不推荐用于生产环境)
sudo setenforce 0

# 永久禁用 SELinux
sudo nano /etc/selinux/config
# 设置: SELINUX=permissive
```

---

## 快速入门命令

安装完成后,以下是一些常用的 Podman 命令:

```bash
# 搜索镜像
podman search nginx

# 拉取镜像
podman pull nginx:latest

# 查看本地镜像
podman images

# 运行容器
podman run -d -p 8080:80 --name webserver nginx

# 查看运行中的容器
podman ps

# 查看所有容器(包括停止的)
podman ps -a

# 停止容器
podman stop webserver

# 启动容器
podman start webserver

# 删除容器
podman rm webserver

# 删除镜像
podman rmi nginx

# 查看容器日志
podman logs webserver

# 进入容器
podman exec -it webserver /bin/bash

# 查看容器详情
podman inspect webserver
```

---

## 进阶: Podman Compose

如果需要使用类似 Docker Compose 的功能:

```bash
# 安装 podman-compose (Python 版本)
pip3 install podman-compose

# 或使用包管理器安装
# Ubuntu/Debian
sudo apt-get install podman-compose

# Fedora
sudo dnf install podman-compose

# 使用方法与 docker-compose 相同
podman-compose up -d
podman-compose down
```

---

## 总结

Podman 是 Docker 的优秀替代品,提供了更好的安全性和灵活性。通过本教程,您应该能够在各种操作系统上成功安装和配置 Podman。

**下一步建议:**
1. 阅读官方文档: https://docs.podman.io/
2. 尝试运行一些容器应用
3. 学习 Podman 的高级特性(Pod、无根容器等)
4. 探索 Podman Desktop 的图形界面功能

如有问题,请访问:
- 官方文档: https://podman.io/
- GitHub 仓库: https://github.com/containers/podman
- 社区论坛: https://github.com/containers/podman/discussions

---

**文档版本**: 1.0  
**最后更新**: 2025年11月3日  
**适用 Podman 版本**: 4.0+
