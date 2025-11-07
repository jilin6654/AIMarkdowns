# Docker完整安装教程

## 目录
1. [Docker简介](#docker简介)
2. [系统要求](#系统要求)
3. [Windows系统安装Docker](#windows系统安装docker)
4. [Linux系统安装Docker](#linux系统安装docker)
5. [macOS系统安装Docker](#macos系统安装docker)
6. [Docker基础配置](#docker基础配置)
7. [Docker常用命令](#docker常用命令)
8. [常见问题解决](#常见问题解决)
9. [进阶配置](#进阶配置)

---

## Docker简介

### 什么是Docker？

Docker 是一个开源的容器化平台，它允许开发者将应用程序及其依赖项打包到一个可移植的容器中，然后发布到任何流行的 Linux 或 Windows 操作系统上。

### Docker的核心优势

- **轻量级**: 容器共享主机操作系统内核，不需要虚拟化整个操作系统
- **可移植性**: 一次构建，到处运行
- **快速部署**: 秒级启动，比传统虚拟机快得多
- **版本控制**: 类似Git的镜像管理
- **隔离性**: 容器之间相互隔离，互不影响
- **资源高效**: 在同一硬件上可以运行更多的应用程序

### Docker核心概念

| 概念 | 说明 |
|-----|------|
| **镜像(Image)** | 只读的模板，包含运行容器所需的文件系统 |
| **容器(Container)** | 镜像的运行实例，可以启动、停止、删除 |
| **仓库(Registry)** | 存储和分发镜像的服务，如Docker Hub |
| **Dockerfile** | 用于构建镜像的文本文件，包含一系列指令 |
| **Docker Compose** | 用于定义和运行多容器Docker应用的工具 |

---

## 系统要求

### Windows系统要求

**Docker Desktop for Windows**
- **操作系统**: Windows 10 64位：专业版、企业版或教育版（Build 19041或更高版本）
- **CPU**: 支持虚拟化的64位处理器，需开启BIOS虚拟化支持
- **内存**: 最低4GB RAM（推荐8GB或更多）
- **磁盘**: 至少20GB可用空间
- **WSL 2**: Windows Subsystem for Linux 2（推荐）

**系统特性要求**:
- 必须启用Hyper-V和容器Windows功能
- 或者启用WSL 2功能

### Linux系统要求

**支持的发行版**:
- Ubuntu 20.04 LTS, 22.04 LTS, 24.04 LTS
- Debian 10, 11, 12
- CentOS 7, 8 Stream, 9 Stream
- RHEL 7, 8, 9
- Fedora 37, 38, 39
- openSUSE Leap 15.4+

**硬件要求**:
- **CPU**: 64位处理器
- **内存**: 最低1GB（推荐2GB或更多）
- **磁盘**: 至少10GB可用空间
- **内核**: Linux kernel 3.10或更高版本（推荐4.0+）

### macOS系统要求

**Docker Desktop for Mac**
- **操作系统**: macOS 11 Big Sur或更高版本
- **硬件**: 2010年或更新的Mac机型
- **CPU**: Intel芯片或Apple Silicon (M1/M2/M3)
- **内存**: 最低4GB RAM（推荐8GB或更多）
- **磁盘**: 至少20GB可用空间

---

## Windows系统安装Docker

### 方法一：安装Docker Desktop（推荐）

#### 步骤1：检查系统要求

1. **检查Windows版本**
   - 按 `Win + R`，输入 `winver`，确认版本号
   - 确保是 Windows 10 Build 19041+ 或 Windows 11

2. **检查虚拟化是否启用**
   - 打开任务管理器（Ctrl + Shift + Esc）
   - 切换到"性能"选项卡
   - 查看CPU部分，确认"虚拟化"状态为"已启用"

3. **如果虚拟化未启用**，需要在BIOS中启用：
   - 重启电脑，进入BIOS设置（通常按F2、F10、Del键）
   - 找到虚拟化选项（Intel VT-x 或 AMD-V）
   - 启用后保存退出

#### 步骤2：启用WSL 2（推荐）

以管理员身份打开PowerShell，执行以下命令：

```powershell
# 启用适用于Linux的Windows子系统
dism.exe /online /enable-feature /featurename:Microsoft-Windows-Subsystem-Linux /all /norestart

# 启用虚拟机平台
dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart

# 重启计算机
Restart-Computer
```

重启后，继续执行：

```powershell
# 下载并安装WSL 2 Linux内核更新包
# 手动下载地址: https://aka.ms/wsl2kernel

# 设置WSL 2为默认版本
wsl --set-default-version 2

# 验证WSL版本
wsl --list --verbose
```

#### 步骤3：下载Docker Desktop

1. 访问Docker官方网站：https://www.docker.com/products/docker-desktop
2. 点击"Download for Windows"按钮
3. 下载 `Docker Desktop Installer.exe`（约500MB）

**国内加速下载**（如果官网下载慢）：
- 阿里云镜像：https://mirrors.aliyun.com/docker-toolbox/windows/docker-desktop/
- 清华大学镜像：https://mirrors.tuna.tsinghua.edu.cn/docker-ce/

#### 步骤4：安装Docker Desktop

1. 双击运行 `Docker Desktop Installer.exe`
2. 在配置页面，确保勾选：
   - ✅ Use WSL 2 instead of Hyper-V (推荐)
   - ✅ Add shortcut to desktop
3. 点击"OK"开始安装
4. 安装完成后点击"Close and restart"重启计算机

#### 步骤5：启动并配置Docker Desktop

1. 启动Docker Desktop应用
2. 接受许可协议
3. 可选：创建Docker账户或跳过登录
4. 等待Docker Engine启动（状态栏显示"Docker Desktop is running"）

#### 步骤6：验证安装

打开命令提示符或PowerShell，执行：

```powershell
# 检查Docker版本
docker --version

# 检查Docker Compose版本
docker compose version

# 运行测试容器
docker run hello-world

# 查看Docker信息
docker info
```

### 方法二：使用Chocolatey安装（命令行方式）

适合喜欢命令行的用户。

#### 安装Chocolatey（如果未安装）

以管理员身份运行PowerShell：

```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
```

#### 使用Chocolatey安装Docker Desktop

```powershell
# 安装Docker Desktop
choco install docker-desktop -y

# 重启计算机
Restart-Computer
```

### Windows系统Docker配置

#### 配置Docker Desktop资源限制

1. 打开Docker Desktop
2. 点击设置图标（齿轮）
3. 选择"Resources"
4. 配置资源分配：
   - **CPUs**: 建议分配一半的CPU核心
   - **Memory**: 建议分配4-8GB内存
   - **Swap**: 建议设置1-2GB
   - **Disk image size**: 根据需求设置（默认60GB）

#### 配置镜像加速器

1. 在Docker Desktop设置中选择"Docker Engine"
2. 编辑配置文件，添加镜像源：

```json
{
  "registry-mirrors": [
    "https://docker.mirrors.ustc.edu.cn",
    "https://hub-mirror.c.163.com",
    "https://mirror.baidubce.com",
    "https://registry.docker-cn.com"
  ],
  "insecure-registries": [],
  "debug": false,
  "experimental": false
}
```

3. 点击"Apply & Restart"

---

## Linux系统安装Docker

### Ubuntu/Debian系统安装

#### 方法一：使用官方脚本（最简单）

```bash
# 下载并执行官方安装脚本
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh

# 启动Docker服务
sudo systemctl start docker
sudo systemctl enable docker

# 验证安装
docker --version
```

#### 方法二：手动安装（推荐，更可控）

**步骤1：卸载旧版本**

```bash
# 移除旧版本Docker
sudo apt-get remove -y docker docker-engine docker.io containerd runc
```

**步骤2：更新系统并安装依赖**

```bash
# 更新软件包索引
sudo apt-get update

# 安装必要依赖
sudo apt-get install -y \
    apt-transport-https \
    ca-certificates \
    curl \
    gnupg \
    lsb-release \
    software-properties-common
```

**步骤3：添加Docker官方GPG密钥**

```bash
# 创建密钥目录
sudo mkdir -p /etc/apt/keyrings

# 下载GPG密钥（使用国内镜像）
curl -fsSL https://mirrors.aliyun.com/docker-ce/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg

# 设置文件权限
sudo chmod a+r /etc/apt/keyrings/docker.gpg
```

**步骤4：添加Docker软件源**

```bash
# 添加阿里云Docker仓库
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://mirrors.aliyun.com/docker-ce/linux/ubuntu \
  $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
```

**步骤5：安装Docker Engine**

```bash
# 更新软件包索引
sudo apt-get update

# 安装Docker及相关组件
sudo apt-get install -y \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-buildx-plugin \
    docker-compose-plugin

# 启动Docker服务
sudo systemctl start docker
sudo systemctl enable docker

# 检查Docker服务状态
sudo systemctl status docker
```

**步骤6：配置用户权限**

```bash
# 将当前用户添加到docker组
sudo usermod -aG docker $USER

# 激活组更改（或注销重新登录）
newgrp docker

# 验证无需sudo即可运行docker
docker ps
```

### CentOS/RHEL系统安装

#### 步骤1：卸载旧版本

```bash
sudo yum remove -y docker \
                  docker-client \
                  docker-client-latest \
                  docker-common \
                  docker-latest \
                  docker-latest-logrotate \
                  docker-logrotate \
                  docker-engine
```

#### 步骤2：安装依赖工具

```bash
sudo yum install -y yum-utils device-mapper-persistent-data lvm2
```

#### 步骤3：添加Docker软件源

```bash
# 使用阿里云镜像源
sudo yum-config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo

# 或使用清华大学镜像源
# sudo yum-config-manager --add-repo https://mirrors.tuna.tsinghua.edu.cn/docker-ce/linux/centos/docker-ce.repo
```

#### 步骤4：安装Docker

```bash
# 安装最新版本Docker
sudo yum install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 启动Docker服务
sudo systemctl start docker
sudo systemctl enable docker

# 验证安装
sudo systemctl status docker
```

#### 步骤5：配置用户权限

```bash
sudo usermod -aG docker $USER
newgrp docker
```

### Fedora系统安装

```bash
# 卸载旧版本
sudo dnf remove docker \
                docker-client \
                docker-client-latest \
                docker-common \
                docker-latest \
                docker-latest-logrotate \
                docker-logrotate \
                docker-selinux \
                docker-engine-selinux \
                docker-engine

# 添加Docker仓库
sudo dnf -y install dnf-plugins-core
sudo dnf config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/fedora/docker-ce.repo

# 安装Docker
sudo dnf install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 启动服务
sudo systemctl start docker
sudo systemctl enable docker

# 配置用户权限
sudo usermod -aG docker $USER
newgrp docker
```

### Arch Linux系统安装

```bash
# 更新系统
sudo pacman -Syu

# 安装Docker
sudo pacman -S docker docker-compose

# 启动服务
sudo systemctl start docker.service
sudo systemctl enable docker.service

# 配置用户权限
sudo usermod -aG docker $USER
newgrp docker
```

---

## macOS系统安装Docker

### 方法一：安装Docker Desktop（推荐）

#### 步骤1：下载Docker Desktop

1. 访问Docker官方网站：https://www.docker.com/products/docker-desktop
2. 根据CPU类型选择下载：
   - **Apple Silicon**: Docker Desktop for Mac with Apple Silicon
   - **Intel Chip**: Docker Desktop for Mac with Intel Chip

#### 步骤2：安装Docker Desktop

1. 打开下载的 `Docker.dmg` 文件
2. 将Docker图标拖动到Applications文件夹
3. 打开Applications，启动Docker应用
4. 首次启动需要输入系统密码授权
5. 等待Docker Engine启动完成

#### 步骤3：验证安装

打开Terminal终端：

```bash
# 检查Docker版本
docker --version

# 检查Docker Compose版本
docker compose version

# 运行测试容器
docker run hello-world

# 查看系统信息
docker info
```

### 方法二：使用Homebrew安装

```bash
# 安装Homebrew（如果未安装）
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# 使用Homebrew安装Docker
brew install --cask docker

# 启动Docker Desktop
open /Applications/Docker.app

# 等待Docker启动完成后验证
docker --version
```

### macOS系统Docker配置

#### 配置资源限制

1. 点击菜单栏Docker图标
2. 选择"Preferences" -> "Resources"
3. 调整资源分配：
   - **CPUs**: 推荐2-4核
   - **Memory**: 推荐4-8GB
   - **Swap**: 推荐1GB
   - **Disk image size**: 根据需求设置

#### 配置镜像加速

1. 选择"Docker Engine"
2. 编辑JSON配置：

```json
{
  "registry-mirrors": [
    "https://docker.mirrors.ustc.edu.cn",
    "https://hub-mirror.c.163.com",
    "https://mirror.baidubce.com"
  ],
  "debug": false,
  "experimental": false
}
```

3. 点击"Apply & Restart"

---

## Docker基础配置

### 配置Docker镜像加速器

#### Linux系统配置

```bash
# 创建或编辑Docker配置文件
sudo mkdir -p /etc/docker

# 写入配置
sudo tee /etc/docker/daemon.json <<-'EOF'
{
  "registry-mirrors": [
    "https://docker.mirrors.ustc.edu.cn",
    "https://hub-mirror.c.163.com",
    "https://mirror.baidubce.com",
    "https://registry.docker-cn.com"
  ],
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "100m",
    "max-file": "3"
  },
  "storage-driver": "overlay2",
  "insecure-registries": [],
  "live-restore": true
}
EOF

# 重新加载配置
sudo systemctl daemon-reload
sudo systemctl restart docker

# 验证配置
docker info | grep "Registry Mirrors" -A 5
```

### 常用镜像加速器列表

| 镜像源 | 地址 | 说明 |
|-------|------|------|
| 中国科技大学 | `https://docker.mirrors.ustc.edu.cn` | 教育网速度快 |
| 网易163 | `https://hub-mirror.c.163.com` | 稳定可靠 |
| 百度云 | `https://mirror.baidubce.com` | 国内访问快 |
| Docker中国 | `https://registry.docker-cn.com` | 官方中国镜像 |
| 阿里云 | `https://<你的ID>.mirror.aliyuncs.com` | 需注册获取 |
| 腾讯云 | `https://mirror.ccs.tencentyun.com` | 腾讯云用户推荐 |

### 获取阿里云个人镜像加速器

1. 访问：https://cr.console.aliyun.com/
2. 登录阿里云账号
3. 点击左侧"镜像加速器"
4. 复制专属加速器地址
5. 添加到Docker配置中

### 配置Docker存储驱动

```bash
# 查看当前存储驱动
docker info | grep "Storage Driver"

# 推荐配置
sudo tee -a /etc/docker/daemon.json <<EOF
{
  "storage-driver": "overlay2",
  "storage-opts": [
    "overlay2.override_kernel_check=true"
  ]
}
EOF

# 重启Docker
sudo systemctl restart docker
```

---

## Docker常用命令

### 镜像管理命令

```bash
# 搜索镜像
docker search nginx

# 拉取镜像
docker pull nginx:latest

# 查看本地镜像
docker images
docker image ls

# 查看镜像详细信息
docker inspect nginx:latest

# 删除镜像
docker rmi nginx:latest
docker image rm nginx:latest

# 删除所有未使用的镜像
docker image prune -a

# 导出镜像
docker save nginx:latest -o nginx.tar

# 导入镜像
docker load -i nginx.tar

# 给镜像打标签
docker tag nginx:latest mynginx:v1.0

# 构建镜像
docker build -t myapp:v1.0 .

# 查看镜像历史
docker history nginx:latest
```

### 容器管理命令

```bash
# 运行容器
docker run -d --name mynginx -p 8080:80 nginx:latest

# 运行容器（交互式）
docker run -it ubuntu:20.04 /bin/bash

# 查看运行中的容器
docker ps

# 查看所有容器（包括停止的）
docker ps -a

# 启动容器
docker start mynginx

# 停止容器
docker stop mynginx

# 重启容器
docker restart mynginx

# 暂停容器
docker pause mynginx

# 恢复容器
docker unpause mynginx

# 删除容器
docker rm mynginx

# 强制删除运行中的容器
docker rm -f mynginx

# 删除所有停止的容器
docker container prune

# 进入运行中的容器
docker exec -it mynginx /bin/bash

# 查看容器日志
docker logs mynginx
docker logs -f mynginx  # 实时查看
docker logs --tail 100 mynginx  # 查看最后100行

# 查看容器详细信息
docker inspect mynginx

# 查看容器资源使用
docker stats mynginx

# 查看容器端口映射
docker port mynginx

# 从容器复制文件到主机
docker cp mynginx:/etc/nginx/nginx.conf ./nginx.conf

# 从主机复制文件到容器
docker cp ./index.html mynginx:/usr/share/nginx/html/

# 查看容器内进程
docker top mynginx
```

### 数据卷管理命令

```bash
# 创建数据卷
docker volume create mydata

# 查看所有数据卷
docker volume ls

# 查看数据卷详细信息
docker volume inspect mydata

# 删除数据卷
docker volume rm mydata

# 删除所有未使用的数据卷
docker volume prune

# 使用数据卷运行容器
docker run -d --name mynginx -v mydata:/usr/share/nginx/html nginx:latest

# 使用绑定挂载
docker run -d --name mynginx -v /host/path:/container/path nginx:latest
```

### 网络管理命令

```bash
# 查看网络列表
docker network ls

# 创建网络
docker network create mynetwork

# 查看网络详细信息
docker network inspect mynetwork

# 删除网络
docker network rm mynetwork

# 删除所有未使用的网络
docker network prune

# 将容器连接到网络
docker network connect mynetwork mynginx

# 断开容器网络连接
docker network disconnect mynetwork mynginx

# 使用自定义网络运行容器
docker run -d --name mynginx --network mynetwork nginx:latest
```

### Docker Compose命令

```bash
# 启动服务（前台）
docker compose up

# 启动服务（后台）
docker compose up -d

# 停止服务
docker compose stop

# 停止并删除容器
docker compose down

# 停止并删除容器、网络、数据卷
docker compose down -v

# 查看服务状态
docker compose ps

# 查看服务日志
docker compose logs
docker compose logs -f  # 实时查看

# 重启服务
docker compose restart

# 构建或重新构建服务
docker compose build

# 拉取服务镜像
docker compose pull

# 执行命令
docker compose exec web bash

# 查看配置
docker compose config

# 扩展服务
docker compose up -d --scale web=3
```

### 系统管理命令

```bash
# 查看Docker版本
docker version

# 查看Docker系统信息
docker info

# 查看Docker磁盘使用
docker system df

# 清理系统（删除未使用的数据）
docker system prune

# 清理系统（包括未使用的镜像）
docker system prune -a

# 清理系统（包括数据卷）
docker system prune -a --volumes

# 查看Docker事件
docker events

# 查看Docker事件（最近10分钟）
docker events --since '10m'

# 登录Docker Hub
docker login

# 登出Docker Hub
docker logout

# 推送镜像到仓库
docker push myusername/myimage:tag
```

---

## 常见问题解决

### Windows系统常见问题

#### 问题1：WSL 2安装失败

**错误信息**：
```
Error code: Wsl/Service/CreateInstance/CreateVm/HCS/HCS_E_HYPERV_NOT_INSTALLED
```

**解决方案**：

1. 确认虚拟化已启用（在BIOS中）
2. 启用Hyper-V功能：

```powershell
# 以管理员身份运行
Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V -All
```

3. 重启计算机

#### 问题2：Docker Desktop启动失败

**解决方案**：

```powershell
# 1. 完全关闭Docker Desktop
Stop-Process -Name "Docker Desktop" -Force

# 2. 清理Docker数据
Remove-Item -Recurse -Force "$env:APPDATA\Docker"
Remove-Item -Recurse -Force "$env:LOCALAPPDATA\Docker"

# 3. 重新启动Docker Desktop
Start-Process "C:\Program Files\Docker\Docker\Docker Desktop.exe"
```

#### 问题3：端口被占用

**错误信息**：
```
Error starting userland proxy: listen tcp 0.0.0.0:80: bind: address already in use
```

**解决方案**：

```powershell
# 查找占用端口的进程
netstat -ano | findstr :80

# 结束进程（替换PID为实际进程ID）
taskkill /PID <PID> /F

# 或更改Docker容器映射端口
docker run -d -p 8080:80 nginx
```

### Linux系统常见问题

#### 问题1：权限被拒绝

**错误信息**：
```
Got permission denied while trying to connect to the Docker daemon socket
```

**解决方案**：

```bash
# 方法1：添加用户到docker组
sudo usermod -aG docker $USER
newgrp docker

# 方法2：修改socket权限（临时）
sudo chmod 666 /var/run/docker.sock

# 方法3：使用sudo
sudo docker ps
```

#### 问题2：Docker服务启动失败

**解决方案**：

```bash
# 查看详细错误日志
sudo journalctl -xeu docker.service

# 检查配置文件语法
sudo docker info

# 验证daemon.json格式
cat /etc/docker/daemon.json | jq .

# 重置Docker（谨慎操作）
sudo systemctl stop docker
sudo rm -rf /var/lib/docker
sudo systemctl start docker
```

#### 问题3：磁盘空间不足

**解决方案**：

```bash
# 查看磁盘使用情况
docker system df

# 清理未使用的镜像
docker image prune -a

# 清理停止的容器
docker container prune

# 清理未使用的卷
docker volume prune

# 清理未使用的网络
docker network prune

# 一键清理所有
docker system prune -a --volumes

# 限制日志文件大小（在daemon.json中配置）
{
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
```

#### 问题4：网络连接问题

**解决方案**：

```bash
# 检查DNS配置
docker run --rm alpine nslookup google.com

# 配置自定义DNS
sudo tee -a /etc/docker/daemon.json <<EOF
{
  "dns": ["8.8.8.8", "114.114.114.114"]
}
EOF

# 重启Docker
sudo systemctl restart docker

# 测试网络
docker run --rm alpine ping -c 4 baidu.com
```

#### 问题5：镜像拉取慢或失败

**解决方案**：

```bash
# 配置多个镜像加速器
sudo tee /etc/docker/daemon.json <<-'EOF'
{
  "registry-mirrors": [
    "https://docker.mirrors.ustc.edu.cn",
    "https://hub-mirror.c.163.com",
    "https://mirror.baidubce.com",
    "https://registry.docker-cn.com"
  ]
}
EOF

# 重启Docker
sudo systemctl daemon-reload
sudo systemctl restart docker

# 验证配置
docker info | grep "Registry Mirrors" -A 5

# 测试拉取
docker pull hello-world
```

### macOS系统常见问题

#### 问题1：Docker Desktop启动慢

**解决方案**：

1. 减少资源分配
2. 禁用不需要的功能
3. 清理Docker数据：

```bash
# 停止Docker
osascript -e 'quit app "Docker"'

# 清理数据
rm -rf ~/Library/Containers/com.docker.docker
rm -rf ~/Library/Application\ Support/Docker\ Desktop

# 重新启动Docker
open /Applications/Docker.app
```

#### 问题2：文件共享性能问题

**解决方案**：

使用Docker卷而不是绑定挂载：

```bash
# 不推荐：绑定挂载
docker run -v /Users/username/project:/app myapp

# 推荐：使用命名卷
docker volume create myproject
docker run -v myproject:/app myapp
```

---

## 进阶配置

### 配置Docker日志

```bash
# 配置日志驱动和大小限制
sudo tee -a /etc/docker/daemon.json <<EOF
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "100m",
    "max-file": "5",
    "compress": "true"
  }
}
EOF

sudo systemctl restart docker
```

### 配置Docker代理

```bash
# 创建systemd配置目录
sudo mkdir -p /etc/systemd/system/docker.service.d

# 创建代理配置文件
sudo tee /etc/systemd/system/docker.service.d/http-proxy.conf <<EOF
[Service]
Environment="HTTP_PROXY=http://proxy.example.com:8080"
Environment="HTTPS_PROXY=http://proxy.example.com:8080"
Environment="NO_PROXY=localhost,127.0.0.1,docker-registry.example.com,.corp"
EOF

# 重新加载并重启
sudo systemctl daemon-reload
sudo systemctl restart docker

# 验证
sudo systemctl show --property=Environment docker
```

### 启用Docker远程访问

⚠️ **警告**：远程访问有安全风险，建议仅在安全网络环境中使用。

```bash
# 编辑Docker服务文件
sudo mkdir -p /etc/systemd/system/docker.service.d
sudo tee /etc/systemd/system/docker.service.d/override.conf <<EOF
[Service]
ExecStart=
ExecStart=/usr/bin/dockerd -H fd:// -H tcp://0.0.0.0:2375
EOF

# 重新加载并重启
sudo systemctl daemon-reload
sudo systemctl restart docker

# 测试远程访问
docker -H tcp://localhost:2375 info
```

### 配置Docker私有仓库

```bash
# 启动私有仓库
docker run -d \
  -p 5000:5000 \
  --restart=always \
  --name registry \
  -v registry-data:/var/lib/registry \
  registry:2

# 推送镜像到私有仓库
docker tag myimage:latest localhost:5000/myimage:latest
docker push localhost:5000/myimage:latest

# 从私有仓库拉取
docker pull localhost:5000/myimage:latest
```

### Docker安全加固

```bash
# 1. 以非root用户运行容器
docker run --user 1000:1000 myapp

# 2. 限制容器资源
docker run --memory="512m" --cpus="1.0" myapp

# 3. 设置只读文件系统
docker run --read-only --tmpfs /tmp myapp

# 4. 禁用特权模式
# 避免使用：docker run --privileged

# 5. 限制容器能力
docker run --cap-drop=ALL --cap-add=NET_BIND_SERVICE myapp

# 6. 使用安全扫描
docker scan myimage:latest
```

### Docker Compose示例

创建 `docker-compose.yml` 文件：

```yaml
version: '3.8'

services:
  web:
    image: nginx:latest
    ports:
      - "8080:80"
    volumes:
      - ./html:/usr/share/nginx/html
      - ./nginx.conf:/etc/nginx/nginx.conf:ro
    networks:
      - webnet
    restart: unless-stopped
    deploy:
      resources:
        limits:
          cpus: '0.5'
          memory: 512M

  db:
    image: mysql:8.0
    environment:
      MYSQL_ROOT_PASSWORD: secretpassword
      MYSQL_DATABASE: mydb
      MYSQL_USER: user
      MYSQL_PASSWORD: password
    volumes:
      - db-data:/var/lib/mysql
    networks:
      - webnet
    restart: unless-stopped

  redis:
    image: redis:alpine
    networks:
      - webnet
    restart: unless-stopped

networks:
  webnet:
    driver: bridge

volumes:
  db-data:
```

启动服务：

```bash
docker compose up -d
```

### Dockerfile最佳实践

创建 `Dockerfile`：

```dockerfile
# 使用官方基础镜像
FROM python:3.11-slim

# 设置工作目录
WORKDIR /app

# 设置环境变量
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1

# 安装系统依赖
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc \
    && rm -rf /var/lib/apt/lists/*

# 复制依赖文件
COPY requirements.txt .

# 安装Python依赖
RUN pip install --no-cache-dir -r requirements.txt

# 复制应用代码
COPY . .

# 创建非root用户
RUN useradd -m -u 1000 appuser && \
    chown -R appuser:appuser /app

# 切换到非root用户
USER appuser

# 暴露端口
EXPOSE 8000

# 健康检查
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD curl -f http://localhost:8000/health || exit 1

# 启动命令
CMD ["python", "app.py"]
```

构建镜像：

```bash
docker build -t myapp:v1.0 .
```

---

## 实用脚本

### Linux完整自动化安装脚本

创建文件 `install-docker.sh`：

```bash
#!/bin/bash
# Docker自动化安装脚本
# 支持: Ubuntu, Debian, CentOS, Fedora
# 使用方法: chmod +x install-docker.sh && sudo ./install-docker.sh

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 打印函数
print_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

# 检测操作系统
detect_os() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS=$ID
        VER=$VERSION_ID
    else
        print_error "无法检测操作系统"
        exit 1
    fi
    print_info "检测到操作系统: $OS $VER"
}

# Ubuntu/Debian安装
install_ubuntu() {
    print_info "开始在Ubuntu/Debian上安装Docker..."
    
    # 卸载旧版本
    apt-get remove -y docker docker-engine docker.io containerd runc 2>/dev/null || true
    
    # 更新并安装依赖
    apt-get update
    apt-get install -y apt-transport-https ca-certificates curl gnupg lsb-release
    
    # 添加GPG密钥
    mkdir -p /etc/apt/keyrings
    curl -fsSL https://mirrors.aliyun.com/docker-ce/linux/$OS/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    
    # 添加软件源
    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://mirrors.aliyun.com/docker-ce/linux/$OS \
      $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
    
    # 安装Docker
    apt-get update
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
}

# CentOS/RHEL安装
install_centos() {
    print_info "开始在CentOS/RHEL上安装Docker..."
    
    # 卸载旧版本
    yum remove -y docker docker-client docker-client-latest docker-common \
                  docker-latest docker-latest-logrotate docker-logrotate docker-engine 2>/dev/null || true
    
    # 安装依赖
    yum install -y yum-utils
    
    # 添加软件源
    yum-config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo
    
    # 安装Docker
    yum install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
}

# Fedora安装
install_fedora() {
    print_info "开始在Fedora上安装Docker..."
    
    # 卸载旧版本
    dnf remove -y docker docker-client docker-client-latest docker-common \
                  docker-latest docker-latest-logrotate docker-logrotate docker-selinux \
                  docker-engine-selinux docker-engine 2>/dev/null || true
    
    # 安装依赖
    dnf -y install dnf-plugins-core
    
    # 添加软件源
    dnf config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/fedora/docker-ce.repo
    
    # 安装Docker
    dnf install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
}

# 配置Docker
configure_docker() {
    print_info "配置Docker..."
    
    # 创建配置文件
    mkdir -p /etc/docker
    cat > /etc/docker/daemon.json <<EOF
{
  "registry-mirrors": [
    "https://docker.mirrors.ustc.edu.cn",
    "https://hub-mirror.c.163.com",
    "https://mirror.baidubce.com",
    "https://registry.docker-cn.com"
  ],
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "100m",
    "max-file": "3"
  },
  "storage-driver": "overlay2",
  "live-restore": true
}
EOF
    
    # 启动Docker
    systemctl daemon-reload
    systemctl start docker
    systemctl enable docker
    
    # 配置用户权限
    if [ -n "$SUDO_USER" ]; then
        usermod -aG docker $SUDO_USER
        print_info "已将用户 $SUDO_USER 添加到docker组"
    fi
}

# 验证安装
verify_installation() {
    print_info "验证Docker安装..."
    
    if docker --version; then
        print_info "Docker版本: $(docker --version)"
    else
        print_error "Docker安装失败"
        exit 1
    fi
    
    if docker compose version; then
        print_info "Docker Compose版本: $(docker compose version)"
    fi
    
    print_info "运行测试容器..."
    if docker run --rm hello-world; then
        print_info "Docker安装成功！"
    else
        print_error "Docker测试失败"
        exit 1
    fi
}

# 主函数
main() {
    echo "========================================="
    echo "  Docker自动化安装脚本"
    echo "========================================="
    
    # 检查root权限
    if [ "$EUID" -ne 0 ]; then
        print_error "请使用root权限运行此脚本"
        print_info "使用方法: sudo $0"
        exit 1
    fi
    
    # 检测操作系统
    detect_os
    
    # 根据系统类型安装
    case $OS in
        ubuntu|debian)
            install_ubuntu
            ;;
        centos|rhel)
            install_centos
            ;;
        fedora)
            install_fedora
            ;;
        *)
            print_error "不支持的操作系统: $OS"
            exit 1
            ;;
    esac
    
    # 配置Docker
    configure_docker
    
    # 验证安装
    verify_installation
    
    echo "========================================="
    print_info "安装完成！"
    print_warning "请注销并重新登录，或执行 'newgrp docker' 使用户组生效"
    echo "========================================="
}

# 执行主函数
main
```

使用方法：

```bash
chmod +x install-docker.sh
sudo ./install-docker.sh
```

---

## 学习资源

### 官方文档
- **Docker官方文档**: https://docs.docker.com/
- **Docker Hub**: https://hub.docker.com/
- **Docker GitHub**: https://github.com/docker

### 在线教程
- **Docker官方教程**: https://docs.docker.com/get-started/
- **Play with Docker**: https://labs.play-with-docker.com/
- **Katacoda Docker课程**: https://www.katacoda.com/courses/docker

### 中文资源
- **Docker中文文档**: http://www.dockerinfo.net/document
- **菜鸟教程Docker**: https://www.runoob.com/docker/docker-tutorial.html
- **Docker从入门到实践**: https://yeasy.gitbook.io/docker_practice/

### 视频教程
- **Docker官方YouTube频道**: https://www.youtube.com/user/dockerrun
- **B站Docker教程**: 搜索"Docker教程"

### 书籍推荐
- 《Docker技术入门与实战》
- 《Docker容器与容器云》
- 《深入浅出Docker》
- 《The Docker Book》

---

## 附录

### Docker命令速查表

```bash
# 容器生命周期管理
docker create      # 创建容器
docker run         # 创建并启动容器
docker start       # 启动容器
docker stop        # 停止容器
docker restart     # 重启容器
docker kill        # 强制停止容器
docker rm          # 删除容器
docker pause       # 暂停容器
docker unpause     # 恢复容器

# 容器操作
docker exec        # 在运行的容器中执行命令
docker attach      # 连接到运行中的容器
docker logs        # 查看容器日志
docker cp          # 在容器和主机间复制文件
docker diff        # 检查容器文件系统的变更
docker top         # 查看容器中运行的进程
docker stats       # 实时显示容器资源使用统计

# 容器rootfs命令
docker commit      # 从容器创建新镜像
docker export      # 导出容器文件系统为tar
docker import      # 导入tar文件创建镜像

# 镜像仓库
docker login       # 登录仓库
docker logout      # 登出仓库
docker pull        # 拉取镜像
docker push        # 推送镜像
docker search      # 搜索镜像

# 本地镜像管理
docker images      # 列出镜像
docker rmi         # 删除镜像
docker tag         # 标记镜像
docker build       # 构建镜像
docker history     # 查看镜像历史
docker save        # 导出镜像
docker load        # 导入镜像
docker inspect     # 查看详细信息

# 系统命令
docker info        # 显示系统信息
docker version     # 显示版本信息
docker events      # 实时获取服务器事件
docker system df   # 显示磁盘使用情况
docker system prune # 清理未使用的数据
```

### 常用Docker运行参数

```bash
docker run [OPTIONS] IMAGE [COMMAND] [ARG...]

常用选项:
-d, --detach              # 后台运行
-i, --interactive         # 保持STDIN打开
-t, --tty                # 分配伪终端
--name                   # 指定容器名称
-p, --publish            # 端口映射 hostPort:containerPort
-P, --publish-all        # 映射所有暴露的端口
-v, --volume             # 挂载卷 hostPath:containerPath
--mount                  # 挂载（更详细的语法）
-e, --env                # 设置环境变量
--env-file               # 从文件读取环境变量
--network                # 指定网络
--restart                # 重启策略 (no|always|on-failure|unless-stopped)
--rm                     # 容器退出时自动删除
-m, --memory             # 内存限制
--cpus                   # CPU限制
--user                   # 指定用户
-w, --workdir            # 工作目录
--privileged             # 特权模式
--read-only              # 只读文件系统
--health-cmd             # 健康检查命令
-h, --hostname           # 设置主机名
--dns                    # 设置DNS服务器
--add-host               # 添加主机名映射
--link                   # 链接到其他容器（已弃用）
```

---

**文档版本**: 2.0  
**最后更新**: 2025年11月3日  
**适用版本**: Docker 24.0+  
**作者**: AI助手

---

## 下一步学习建议

1. **基础实践**: 运行简单的容器，熟悉基本命令
2. **Dockerfile**: 学习编写Dockerfile构建自定义镜像
3. **Docker Compose**: 管理多容器应用
4. **网络和存储**: 深入理解Docker网络和数据持久化
5. **生产部署**: 学习Docker Swarm或Kubernetes
6. **安全实践**: 了解容器安全最佳实践
7. **CI/CD集成**: 将Docker集成到持续集成/持续部署流程

祝您学习愉快！🐳
