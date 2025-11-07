# Linux安装Docker完整指南

## 目录
1. [环境要求](#环境要求)
2. [Ubuntu系统安装Docker](#ubuntu系统安装docker)
3. [CentOS/RHEL系统安装Docker](#centosrhel系统安装docker)
4. [配置Docker镜像加速器](#配置docker镜像加速器)
5. [常见问题处理](#常见问题处理)
6. [验证安装](#验证安装)

---

## 环境要求

### 支持的操作系统
- **Ubuntu**: 20.04 LTS, 22.04 LTS, 23.04 或更高版本
- **Debian**: 11 (Bullseye), 12 (Bookworm) 或更高版本
- **CentOS**: 7.x, 8.x (Stream)
- **RHEL**: 7.x, 8.x, 9.x
- **Fedora**: 36, 37, 38 或更高版本

### 硬件要求
- **CPU**: 64位处理器
- **内存**: 最低1GB，推荐2GB以上
- **磁盘**: 最低10GB可用空间

### 软件要求
- **Docker版本**: 20.10或更高版本
- **内核版本**: Linux内核 3.10 或更高版本

---

## Ubuntu系统安装Docker

### 方法一：使用官方脚本（最简单）

```bash
# 下载并执行Docker官方安装脚本
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh

# 启动Docker服务
sudo systemctl start docker
sudo systemctl enable docker

# 验证安装
sudo docker --version
```

### 方法二：手动安装（推荐，更可控）

#### 步骤1：更新系统并安装依赖

```bash
# 更新软件包列表
sudo apt-get update

# 安装必要的依赖包
sudo apt-get install -y \
    apt-transport-https \
    ca-certificates \
    curl \
    gnupg \
    lsb-release
```

#### 步骤2：添加Docker官方GPG密钥

**使用国内镜像源（推荐）：**

```bash
# 创建密钥存储目录
sudo mkdir -p /etc/apt/keyrings

# 方法1：使用阿里云镜像（推荐）
curl -fsSL https://mirrors.aliyun.com/docker-ce/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg

# 方法2：使用清华大学镜像
# curl -fsSL https://mirrors.tuna.tsinghua.edu.cn/docker-ce/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg

# 方法3：使用百度云镜像
# curl -fsSL https://mirror.baidubce.com/docker-ce/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
```

**使用官方源（国外服务器）：**

```bash
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
```

#### 步骤3：添加Docker软件源

**使用国内镜像源：**

```bash
# 使用阿里云镜像
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://mirrors.aliyun.com/docker-ce/linux/ubuntu \
  $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

# 使用清华大学镜像
# echo \
#   "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://mirrors.tuna.tsinghua.edu.cn/docker-ce/linux/ubuntu \
#   $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
```

**使用官方源：**

```bash
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
```

#### 步骤4：安装Docker Engine

```bash
# 更新软件包索引
sudo apt-get update

# 安装Docker及相关组件
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 启动Docker服务
sudo systemctl start docker
sudo systemctl enable docker

# 验证Docker版本
sudo docker --version
```

#### 步骤5：配置当前用户权限（可选）

```bash
# 将当前用户添加到docker组
sudo usermod -aG docker $USER

# 重新登录或执行以下命令使更改生效
newgrp docker

# 验证无需sudo即可运行docker命令
docker ps
```

---

## CentOS/RHEL系统安装Docker

### 方法一：使用官方脚本

```bash
# 下载并执行Docker官方安装脚本
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh

# 启动Docker服务
sudo systemctl start docker
sudo systemctl enable docker
```

### 方法二：手动安装（推荐）

#### 步骤1：卸载旧版本

```bash
# 卸载旧版本Docker
sudo yum remove -y docker \
                  docker-client \
                  docker-client-latest \
                  docker-common \
                  docker-latest \
                  docker-latest-logrotate \
                  docker-logrotate \
                  docker-engine
```

#### 步骤2：安装依赖

```bash
# 安装yum-utils
sudo yum install -y yum-utils
```

#### 步骤3：添加Docker软件源

**使用国内镜像源（推荐）：**

```bash
# 使用阿里云镜像
sudo yum-config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo

# 使用清华大学镜像
# sudo yum-config-manager --add-repo https://mirrors.tuna.tsinghua.edu.cn/docker-ce/linux/centos/docker-ce.repo
```

**使用官方源：**

```bash
sudo yum-config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo
```

#### 步骤4：安装Docker Engine

```bash
# 安装Docker及相关组件
sudo yum install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 启动Docker服务
sudo systemctl start docker
sudo systemctl enable docker

# 验证Docker版本
sudo docker --version
```

#### 步骤5：配置用户权限（可选）

```bash
# 将当前用户添加到docker组
sudo usermod -aG docker $USER

# 重新登录或执行
newgrp docker
```

---

## 配置Docker镜像加速器

为了加快Docker镜像下载速度，建议配置国内镜像加速器。

### 方法一：配置多个镜像源（推荐）

```bash
# 创建或编辑Docker配置文件
sudo mkdir -p /etc/docker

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
  "storage-driver": "overlay2"
}
EOF

# 重启Docker服务
sudo systemctl daemon-reload
sudo systemctl restart docker

# 验证配置
sudo docker info | grep "Registry Mirrors" -A 5
```

### 可用的国内镜像源列表

| 镜像源 | 地址 | 说明 |
|-------|------|------|
| 中国科技大学 | `https://docker.mirrors.ustc.edu.cn` | 稳定可靠 |
| 网易 | `https://hub-mirror.c.163.com` | 速度较快 |
| 百度云 | `https://mirror.baidubce.com` | 国内访问快 |
| Docker中国 | `https://registry.docker-cn.com` | 官方中国镜像 |
| 阿里云 | `https://<你的ID>.mirror.aliyuncs.com` | 需要注册 |

### 阿里云个人镜像加速器

如果需要更稳定的镜像加速服务，可以使用阿里云个人镜像加速器：

1. 访问阿里云容器镜像服务：https://cr.console.aliyun.com/
2. 登录后进入"镜像加速器"页面
3. 获取专属加速器地址，如：`https://abc123.mirror.aliyuncs.com`
4. 配置到 `daemon.json` 中

---

## 常见问题处理

### 问题1：GPG密钥文件已存在

**错误信息：**
```
File '/etc/apt/keyrings/docker.gpg' exists. Overwrite? (y/N)
```

**解决方案：**
```bash
# 删除旧的GPG密钥文件
sudo rm -f /etc/apt/keyrings/docker.gpg
sudo rm -f /usr/share/keyrings/docker-archive-keyring.gpg

# 重新下载GPG密钥
curl -fsSL https://mirrors.aliyun.com/docker-ce/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
```

### 问题2：SSL连接被重置

**错误信息：**
```
curl: (35) OpenSSL SSL_connect: Connection reset by peer
```

**解决方案：**

```bash
# 方案1：更新CA证书
sudo apt-get update
sudo apt-get install -y ca-certificates

# 方案2：检查网络连接
ping mirrors.aliyun.com
curl -I https://mirrors.aliyun.com

# 方案3：临时禁用IPv6（如果IPv6有问题）
sudo sysctl -w net.ipv6.conf.all.disable_ipv6=1
sudo sysctl -w net.ipv6.conf.default.disable_ipv6=1

# 方案4：使用HTTP代理（如果有代理）
export http_proxy=http://proxy.example.com:8080
export https_proxy=http://proxy.example.com:8080

# 方案5：更换镜像源
# 尝试使用清华、百度等其他镜像源
```

### 问题3：GPG no valid OpenPGP data found

**错误信息：**
```
gpg: no valid OpenPGP data found
```

**解决方案：**

```bash
# 分步下载和导入GPG密钥

# 1. 下载GPG密钥到临时文件
curl -fsSL https://mirrors.aliyun.com/docker-ce/linux/ubuntu/gpg -o /tmp/docker.gpg

# 2. 验证文件是否完整
file /tmp/docker.gpg
# 应显示：/tmp/docker.gpg: PGP public key block

# 3. 如果文件正常，转换并保存
sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg < /tmp/docker.gpg

# 4. 清理临时文件
rm /tmp/docker.gpg

# 5. 验证GPG密钥
gpg --show-keys /etc/apt/keyrings/docker.gpg
```

### 问题4：Docker服务无法启动

**解决方案：**

```bash
# 查看Docker服务状态
sudo systemctl status docker

# 查看详细日志
sudo journalctl -xeu docker.service

# 常见原因和解决方法：

# 1. 端口被占用
sudo netstat -tulpn | grep 2375
sudo lsof -i :2375

# 2. 配置文件错误
sudo docker info
sudo cat /etc/docker/daemon.json | jq .

# 3. 存储驱动问题
# 检查并修改storage-driver
sudo dockerd --storage-driver=overlay2

# 4. 重置Docker
sudo systemctl stop docker
sudo rm -rf /var/lib/docker
sudo systemctl start docker
```

### 问题5：权限被拒绝

**错误信息：**
```
Got permission denied while trying to connect to the Docker daemon socket
```

**解决方案：**

```bash
# 方法1：将用户添加到docker组
sudo usermod -aG docker $USER
newgrp docker

# 方法2：修改socket权限
sudo chmod 666 /var/run/docker.sock

# 方法3：使用sudo运行docker命令
sudo docker ps
```

### 问题6：磁盘空间不足

**清理Docker占用的磁盘空间：**

```bash
# 查看磁盘使用情况
sudo docker system df

# 清理未使用的镜像
sudo docker image prune -a

# 清理未使用的容器
sudo docker container prune

# 清理未使用的卷
sudo docker volume prune

# 清理未使用的网络
sudo docker network prune

# 一键清理所有未使用资源
sudo docker system prune -a --volumes
```

---

## 验证安装

### 基本验证

```bash
# 1. 检查Docker版本
docker --version
# 输出示例：Docker version 24.0.5, build ced0996

# 2. 查看Docker信息
docker info

# 3. 运行测试容器
docker run --rm hello-world

# 4. 查看运行的容器
docker ps

# 5. 查看所有容器（包括停止的）
docker ps -a

# 6. 查看已下载的镜像
docker images
```

### 高级验证

```bash
# 1. 测试容器网络
docker run --rm alpine ping -c 4 baidu.com

# 2. 测试容器存储
docker run --rm -v /tmp/test:/data alpine sh -c "echo 'test' > /data/test.txt && cat /data/test.txt"

# 3. 测试Docker Compose
docker compose version

# 4. 查看Docker系统事件
docker events --since '10m' --until '1m'

# 5. 检查Docker守护进程状态
sudo systemctl status docker
```

---

## 完整自动化安装脚本

### Ubuntu系统完整安装脚本

创建文件 `install-docker-ubuntu.sh`:

```bash
#!/bin/bash
# Docker自动化安装脚本 - Ubuntu系统
# 使用方法: chmod +x install-docker-ubuntu.sh && ./install-docker-ubuntu.sh

set -e

echo "========================================="
echo "开始安装Docker - Ubuntu系统"
echo "========================================="

# 卸载旧版本
echo "步骤1: 卸载旧版本Docker..."
sudo apt-get remove -y docker docker-engine docker.io containerd runc 2>/dev/null || true

# 更新软件包
echo "步骤2: 更新系统软件包..."
sudo apt-get update

# 安装依赖
echo "步骤3: 安装必要依赖..."
sudo apt-get install -y \
    apt-transport-https \
    ca-certificates \
    curl \
    gnupg \
    lsb-release

# 创建密钥目录
echo "步骤4: 配置GPG密钥..."
sudo mkdir -p /etc/apt/keyrings
sudo rm -f /etc/apt/keyrings/docker.gpg

# 下载GPG密钥（使用阿里云镜像）
echo "下载Docker GPG密钥..."
curl -fsSL https://mirrors.aliyun.com/docker-ce/linux/ubuntu/gpg -o /tmp/docker.gpg

# 验证下载的文件
if [ ! -s /tmp/docker.gpg ]; then
    echo "错误：GPG密钥下载失败，尝试使用清华镜像..."
    curl -fsSL https://mirrors.tuna.tsinghua.edu.cn/docker-ce/linux/ubuntu/gpg -o /tmp/docker.gpg
fi

# 转换GPG密钥格式
sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg < /tmp/docker.gpg
rm /tmp/docker.gpg

# 设置Docker仓库
echo "步骤5: 配置Docker软件源..."
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://mirrors.aliyun.com/docker-ce/linux/ubuntu \
  $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

# 更新软件包索引
sudo apt-get update

# 安装Docker Engine
echo "步骤6: 安装Docker Engine..."
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 启动Docker
echo "步骤7: 启动Docker服务..."
sudo systemctl start docker
sudo systemctl enable docker

# 配置镜像加速器
echo "步骤8: 配置Docker镜像加速器..."
sudo mkdir -p /etc/docker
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
  "storage-driver": "overlay2"
}
EOF

# 重启Docker
sudo systemctl daemon-reload
sudo systemctl restart docker

# 配置用户权限
echo "步骤9: 配置用户权限..."
sudo usermod -aG docker $USER

# 验证安装
echo "步骤10: 验证Docker安装..."
sudo docker --version
sudo docker run --rm hello-world

echo "========================================="
echo "Docker安装完成！"
echo "========================================="
echo "Docker版本: $(sudo docker --version)"
echo "请注销并重新登录以使用户组更改生效"
echo "或执行: newgrp docker"
echo "========================================="
```

### CentOS系统完整安装脚本

创建文件 `install-docker-centos.sh`:

```bash
#!/bin/bash
# Docker自动化安装脚本 - CentOS系统
# 使用方法: chmod +x install-docker-centos.sh && ./install-docker-centos.sh

set -e

echo "========================================="
echo "开始安装Docker - CentOS系统"
echo "========================================="

# 卸载旧版本
echo "步骤1: 卸载旧版本Docker..."
sudo yum remove -y docker \
                  docker-client \
                  docker-client-latest \
                  docker-common \
                  docker-latest \
                  docker-latest-logrotate \
                  docker-logrotate \
                  docker-engine 2>/dev/null || true

# 安装依赖
echo "步骤2: 安装必要依赖..."
sudo yum install -y yum-utils device-mapper-persistent-data lvm2

# 添加Docker仓库
echo "步骤3: 配置Docker软件源..."
sudo yum-config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo

# 安装Docker
echo "步骤4: 安装Docker Engine..."
sudo yum install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 启动Docker
echo "步骤5: 启动Docker服务..."
sudo systemctl start docker
sudo systemctl enable docker

# 配置镜像加速器
echo "步骤6: 配置Docker镜像加速器..."
sudo mkdir -p /etc/docker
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
  "storage-driver": "overlay2"
}
EOF

# 重启Docker
sudo systemctl daemon-reload
sudo systemctl restart docker

# 配置用户权限
echo "步骤7: 配置用户权限..."
sudo usermod -aG docker $USER

# 验证安装
echo "步骤8: 验证Docker安装..."
sudo docker --version
sudo docker run --rm hello-world

echo "========================================="
echo "Docker安装完成！"
echo "========================================="
echo "Docker版本: $(sudo docker --version)"
echo "请注销并重新登录以使用户组更改生效"
echo "或执行: newgrp docker"
echo "========================================="
```

---

## 卸载Docker

### Ubuntu系统卸载

```bash
# 1. 停止Docker服务
sudo systemctl stop docker

# 2. 卸载Docker软件包
sudo apt-get purge -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 3. 删除Docker数据目录
sudo rm -rf /var/lib/docker
sudo rm -rf /var/lib/containerd
sudo rm -rf /etc/docker

# 4. 删除Docker配置文件
sudo rm -f /etc/apt/sources.list.d/docker.list
sudo rm -f /etc/apt/keyrings/docker.gpg

# 5. 删除Docker组
sudo groupdel docker

# 6. 清理残留文件
sudo apt-get autoremove -y
sudo apt-get autoclean
```

### CentOS系统卸载

```bash
# 1. 停止Docker服务
sudo systemctl stop docker

# 2. 卸载Docker软件包
sudo yum remove -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 3. 删除Docker数据目录
sudo rm -rf /var/lib/docker
sudo rm -rf /var/lib/containerd
sudo rm -rf /etc/docker

# 4. 删除Docker仓库配置
sudo rm -f /etc/yum.repos.d/docker-ce.repo

# 5. 删除Docker组
sudo groupdel docker

# 6. 清理缓存
sudo yum clean all
```

---

## 参考资源

- **Docker官方文档**: https://docs.docker.com/
- **Docker Hub**: https://hub.docker.com/
- **阿里云容器镜像服务**: https://cr.console.aliyun.com/
- **Docker中国官方镜像**: https://registry.docker-cn.com/

---

**文档版本**: 1.0  
**最后更新**: 2025年10月31日  
**作者**: AI助手  
**适用版本**: Docker 20.10+
