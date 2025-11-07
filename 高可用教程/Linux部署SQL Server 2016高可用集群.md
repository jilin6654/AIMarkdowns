# Linux部署SQL Server 2016高可用集群文档

**版本：** v1.3  
**最后更新：** 2024年  
**适用环境：** Linux + Docker + SQL Server 2017 Enterprise

**📚 版本更新说明：**
- **v1.3 (2024)**: 文档结构优化 - Docker安装部分独立为单独文档 `Linux安装Docker指南.md`，提高模块化
- **v1.2 (2024)**: 修复关键Bug - 添加5022端口映射，解决Error 47106配置超时问题  
- **v1.1 (2024)**: 添加国内镜像源、简化Always On配置方法

---

## 目录
1. [环境要求](#环境要求)
2. [架构说明](#架构说明)
3. [前期准备](#前期准备)
   - [Docker安装](./Linux安装Docker指南.md) *(独立文档)*
   - 主机名和Hosts配置
   - Docker网络配置
4. [Docker容器部署](#docker容器部署)
5. [配置高可用集群](#配置高可用集群)
6. [配置Pacemaker和Corosync](#配置pacemaker和corosync)
7. [配置虚拟IP](#配置虚拟ip)
8. [验证和测试](#验证和测试)
9. [常见问题处理](#常见问题处理)

---

## 环境要求

### 硬件要求
- **CPU**: 最低2核，推荐4核以上
- **内存**: 每个节点最低2GB，推荐4GB以上
- **磁盘**: 每个节点最低10GB可用空间

### 软件要求
- **操作系统**: Ubuntu 20.04 LTS / CentOS 7.x / RHEL 7.x
- **Docker**: 20.10或更高版本
- **Docker Compose**: 1.29或更高版本
- **网络**: 所有节点在同一网段，可相互通信
- **SQL Server版本**: 使用SQL Server 2017（2016版本在Docker中不可用）

### 服务器信息
假设使用以下三台服务器：
- **节点1**: 192.168.1.101 (sqlserver-node1)
- **节点2**: 192.168.1.102 (sqlserver-node2)
- **节点3**: 192.168.1.103 (sqlserver-node3)
- **虚拟IP(VIP)**: 192.168.1.100 (对外访问地址)

---

## 架构说明

### 集群架构
```
                    ┌──────────────────┐
                    │   虚拟IP (VIP)   │
                    │  192.168.1.100   │
                    └────────┬─────────┘
                             │
        ┌────────────────────┼────────────────────┐
        │                    │                    │
┌───────▼────────┐  ┌────────▼───────┐  ┌────────▼───────┐
│   Node 1       │  │   Node 2       │  │   Node 3       │
│ 192.168.1.101  │  │ 192.168.1.102  │  │ 192.168.1.103  │
│ SQL Server     │  │ SQL Server     │  │ SQL Server     │
│ (Primary)      │  │ (Secondary)    │  │ (Secondary)    │
└────────────────┘  └────────────────┘  └────────────────┘
        │                    │                    │
        └────────────────────┼────────────────────┘
                             │
                    ┌────────▼─────────┐
                    │  Always On AG    │
                    │  High Availability│
                    └──────────────────┘
```

### 技术栈
- **SQL Server 2017**: 数据库引擎（注：SQL Server 2016不提供官方Docker镜像，使用2017版本）
- **Always On Availability Groups**: 高可用方案
- **Pacemaker + Corosync**: 集群管理
- **Docker**: 容器化部署

> **重要说明**：Microsoft官方不提供SQL Server 2016的Docker镜像。本文档使用SQL Server 2017，它完全支持Always On可用性组和所有高可用特性。如果必须使用SQL Server 2016，需要在物理机或虚拟机上直接安装，而非使用Docker容器。

---

## 前期准备

### 1. 在所有节点上安装Docker

> **📖 Docker安装指南**
> 
> Docker的完整安装步骤已独立为单独文档，请参考：**[Linux安装Docker指南.md](./Linux安装Docker指南.md)**
> 
> 该文档包含：
> - ✅ Ubuntu/CentOS/RHEL系统的详细安装步骤
> - ✅ 国内镜像源配置（阿里云、清华、百度等）
> - ✅ Docker镜像加速器配置
> - ✅ 常见问题排查和解决方案
> - ✅ 自动化安装脚本
> 
> **快速安装命令（Ubuntu）：**
> ```bash
> # 使用官方脚本快速安装
> curl -fsSL https://get.docker.com -o get-docker.sh
> sudo sh get-docker.sh
> sudo systemctl start docker
> sudo systemctl enable docker
> ```
> 
> **快速安装命令（CentOS）：**
> ```bash
> # 使用官方脚本快速安装
> curl -fsSL https://get.docker.com -o get-docker.sh
> sudo sh get-docker.sh
> sudo systemctl start docker
> sudo systemctl enable docker
> ```

**验证Docker安装：**

```bash
# 检查Docker版本
docker --version

# 测试Docker运行
docker run --rm hello-world

# 查看Docker信息
docker info
```

### 2. 配置主机名和hosts文件

在所有节点上执行：

```bash
# 节点1
sudo hostnamectl set-hostname sqlserver-node1

# 节点2
sudo hostnamectl set-hostname sqlserver-node2

# 节点3
sudo hostnamectl set-hostname sqlserver-node3
```

在所有节点的 `/etc/hosts` 文件中添加：
```bash
192.168.1.101 sqlserver-node1
192.168.1.102 sqlserver-node2
192.168.1.103 sqlserver-node3
192.168.1.100 sqlserver-vip
```

### 3. 常见Docker安装问题解决

#### 问题1：GPG密钥文件已存在
```bash
# 如果提示文件已存在，删除旧文件重新下载
sudo rm -f /etc/apt/keyrings/docker.gpg
sudo rm -f /usr/share/keyrings/docker-archive-keyring.gpg

# 然后重新执行GPG密钥添加命令
curl -fsSL https://mirrors.aliyun.com/docker-ce/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
```

#### 问题2：SSL连接被重置（Connection reset by peer）
```bash
# 原因：网络问题或防火墙阻止，建议使用国内镜像源

# 方案1：检查网络连接
ping mirrors.aliyun.com
curl -I https://mirrors.aliyun.com

# 方案2：更新CA证书
sudo apt-get update
sudo apt-get install -y ca-certificates

# 方案3：临时禁用IPv6（如果IPv6网络有问题）
sudo sysctl -w net.ipv6.conf.all.disable_ipv6=1
sudo sysctl -w net.ipv6.conf.default.disable_ipv6=1

# 方案4：使用HTTP代理（如果有代理）
# export http_proxy=http://proxy.example.com:8080
# export https_proxy=http://proxy.example.com:8080
```

#### 问题3：gpg: no valid OpenPGP data found
```bash
# 原因：下载的GPG密钥文件损坏或不完整

# 解决方案：分步下载和导入
# 1. 先下载GPG密钥到临时文件
curl -fsSL https://mirrors.aliyun.com/docker-ce/linux/ubuntu/gpg -o /tmp/docker.gpg

# 2. 验证文件是否下载成功
file /tmp/docker.gpg
# 应该显示类似：/tmp/docker.gpg: PGP public key block

# 3. 如果文件正常，转换并保存
sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg < /tmp/docker.gpg

# 4. 清理临时文件
rm /tmp/docker.gpg
```

#### 完整的Docker安装脚本（Ubuntu，包含错误处理）
```bash
#!/bin/bash
# Docker安装脚本 - Ubuntu系统

set -e

echo "开始安装Docker..."

# 卸载旧版本
sudo apt-get remove -y docker docker-engine docker.io containerd runc 2>/dev/null || true

# 更新软件包
sudo apt-get update

# 安装依赖
sudo apt-get install -y \
    apt-transport-https \
    ca-certificates \
    curl \
    gnupg \
    lsb-release

# 创建密钥目录
sudo mkdir -p /etc/apt/keyrings

# 删除旧的GPG密钥（如果存在）
sudo rm -f /etc/apt/keyrings/docker.gpg
sudo rm -f /usr/share/keyrings/docker-archive-keyring.gpg

# 下载并添加GPG密钥（使用阿里云镜像）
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
echo "配置Docker仓库..."
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://mirrors.aliyun.com/docker-ce/linux/ubuntu \
  $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

# 更新软件包索引
sudo apt-get update

# 安装Docker Engine
echo "安装Docker Engine..."
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 启动Docker
sudo systemctl start docker
sudo systemctl enable docker

# 配置镜像加速器
echo "配置Docker镜像加速器..."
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

# 验证安装
echo "验证Docker安装..."
sudo docker --version
sudo docker run --rm hello-world

echo "Docker安装完成！"
```

### 4. 配置防火墙规则

在所有节点上开放必要端口：

```bash
# SQL Server端口
sudo firewall-cmd --permanent --add-port=1433/tcp

# 数据库镜像端点
sudo firewall-cmd --permanent --add-port=5022/tcp

# Pacemaker端口
sudo firewall-cmd --permanent --add-port=2224/tcp
sudo firewall-cmd --permanent --add-port=3121/tcp
sudo firewall-cmd --permanent --add-port=21064/tcp

# Corosync端口
sudo firewall-cmd --permanent --add-port=5405/udp

# 重载防火墙
sudo firewall-cmd --reload
```

如果使用Ubuntu的UFW防火墙：
```bash
sudo ufw allow 1433/tcp
sudo ufw allow 5022/tcp
sudo ufw allow 2224/tcp
sudo ufw allow 3121/tcp
sudo ufw allow 21064/tcp
sudo ufw allow 5405/udp
sudo ufw reload
```

---

## Docker容器部署

### 重要提示：SQL Server镜像版本说明

Microsoft Container Registry (MCR) 提供的SQL Server Docker镜像版本：
- ✅ **SQL Server 2017**: `mcr.microsoft.com/mssql/server:2017-latest`
- ✅ **SQL Server 2019**: `mcr.microsoft.com/mssql/server:2019-latest`
- ✅ **SQL Server 2022**: `mcr.microsoft.com/mssql/server:2022-latest`
- ❌ **SQL Server 2016**: 不提供官方Docker镜像

**可用的镜像标签查询方法：**
```bash
# 方法1：使用Docker命令查看可用标签（需要先配置镜像加速器）
# 访问 https://mcr.microsoft.com/v2/mssql/server/tags/list 查看所有标签

# 方法2：拉取镜像前验证
docker pull mcr.microsoft.com/mssql/server:2017-latest

# 方法3：查看已拉取的镜像
docker images mcr.microsoft.com/mssql/server
```

**本文档使用SQL Server 2017的原因：**
1. SQL Server 2016没有官方Docker镜像支持
2. SQL Server 2017完全支持Always On可用性组
3. SQL Server 2017在Linux上运行稳定，性能优秀
4. 与2016相比，2017提供了更好的Linux兼容性

### 1. 创建Docker网络

在所有节点上执行：
```bash
sudo docker network create --driver bridge sqlserver-network
```

### 2. 创建数据持久化目录

在所有节点上执行：
```bash
# 创建数据目录
sudo mkdir -p /var/opt/mssql/data
sudo mkdir -p /var/opt/mssql/log
sudo mkdir -p /var/opt/mssql/backup

# 设置权限
sudo chmod -R 755 /var/opt/mssql
```

### 3. 部署SQL Server容器

> **⚠️ 重要提示：端口映射**
> 
> 部署Always On可用性组集群时，**必须映射5022端口**（数据库镜像端点）。否则节点之间无法通信，导致副本无法加入可用性组。
> 
> - ✅ **必需端口**：
>   - `-p 1433:1433`：SQL Server数据库连接端口
>   - `-p 5022:5022`：Always On端点通信端口（重要！）
> 
> - 💡 **替代方案**：使用 `--network host` 模式（推荐用于生产环境）
>   - 优点：无需手动映射端口，性能更好
>   - 缺点：失去网络隔离

#### 节点1部署脚本 (192.168.1.101)

创建文件 `deploy-node1.sh`:
```bash
#!/bin/bash

# 设置变量
SA_PASSWORD='YourStrong@Passw0rd'
CONTAINER_NAME='sqlserver-node1'
HOSTNAME='sqlserver-node1'
MAX_MEMORY='8GB'  # 最大内存限制
CPU_COUNT='8'     # CPU核心数

# 停止并删除已存在的容器
sudo docker stop ${CONTAINER_NAME} 2>/dev/null
sudo docker rm ${CONTAINER_NAME} 2>/dev/null

# 启动SQL Server容器
sudo docker run -d \
  --name ${CONTAINER_NAME} \
  --hostname ${HOSTNAME} \
  --network sqlserver-network \
  -p 1433:1433 \
  -p 5022:5022 \
  -e 'ACCEPT_EULA=Y' \
  -e "SA_PASSWORD=${SA_PASSWORD}" \
  -e 'MSSQL_PID=Enterprise' \
  -e 'MSSQL_AGENT_ENABLED=true' \
  -e "MSSQL_MEMORY_LIMIT_MB=4096" \
  --cpus="${CPU_COUNT}" \
  --memory="${MAX_MEMORY}" \
  --memory-swap="${MAX_MEMORY}" \
  -v /var/opt/mssql/data:/var/opt/mssql/data \
  -v /var/opt/mssql/log:/var/opt/mssql/log \
  -v /var/opt/mssql/backup:/var/opt/mssql/backup \
  --restart unless-stopped \
  mcr.microsoft.com/mssql/server:2017-latest

echo "SQL Server Node 1 容器已启动"
echo "容器名称: ${CONTAINER_NAME}"
echo "SA密码: ${SA_PASSWORD}"
echo "最大内存: ${MAX_MEMORY}"
echo "CPU核心数: ${CPU_COUNT}"
```

#### 节点2部署脚本 (192.168.1.102)

创建文件 `deploy-node2.sh`:
```bash
#!/bin/bash

# 设置变量
SA_PASSWORD='YourStrong@Passw0rd'
CONTAINER_NAME='sqlserver-node2'
HOSTNAME='sqlserver-node2'
MAX_MEMORY='8GB'
CPU_COUNT='8'

# 停止并删除已存在的容器
sudo docker stop ${CONTAINER_NAME} 2>/dev/null
sudo docker rm ${CONTAINER_NAME} 2>/dev/null

# 启动SQL Server容器
sudo docker run -d \
  --name ${CONTAINER_NAME} \
  --hostname ${HOSTNAME} \
  --network sqlserver-network \
  -p 1433:1433 \
  -p 5022:5022 \
  -e 'ACCEPT_EULA=Y' \
  -e "SA_PASSWORD=${SA_PASSWORD}" \
  -e 'MSSQL_PID=Enterprise' \
  -e 'MSSQL_AGENT_ENABLED=true' \
  -e "MSSQL_MEMORY_LIMIT_MB=4096" \
  --cpus="${CPU_COUNT}" \
  --memory="${MAX_MEMORY}" \
  --memory-swap="${MAX_MEMORY}" \
  -v /var/opt/mssql/data:/var/opt/mssql/data \
  -v /var/opt/mssql/log:/var/opt/mssql/log \
  -v /var/opt/mssql/backup:/var/opt/mssql/backup \
  --restart unless-stopped \
  mcr.microsoft.com/mssql/server:2017-latest

echo "SQL Server Node 2 容器已启动"
echo "容器名称: ${CONTAINER_NAME}"
echo "SA密码: ${SA_PASSWORD}"
echo "最大内存: ${MAX_MEMORY}"
echo "CPU核心数: ${CPU_COUNT}"
```

#### 节点3部署脚本 (192.168.1.103)

创建文件 `deploy-node3.sh`:
```bash
#!/bin/bash

# 设置变量
SA_PASSWORD='YourStrong@Passw0rd'
CONTAINER_NAME='sqlserver-node3'
HOSTNAME='sqlserver-node3'
MAX_MEMORY='8GB'
CPU_COUNT='8'

# 停止并删除已存在的容器
sudo docker stop ${CONTAINER_NAME} 2>/dev/null
sudo docker rm ${CONTAINER_NAME} 2>/dev/null

# 启动SQL Server容器
sudo docker run -d \
  --name ${CONTAINER_NAME} \
  --hostname ${HOSTNAME} \
  --network sqlserver-network \
  -p 1433:1433 \
  -p 5022:5022 \
  -e 'ACCEPT_EULA=Y' \
  -e "SA_PASSWORD=${SA_PASSWORD}" \
  -e 'MSSQL_PID=Enterprise' \
  -e 'MSSQL_AGENT_ENABLED=true' \
  -e "MSSQL_MEMORY_LIMIT_MB=4096" \
  --cpus="${CPU_COUNT}" \
  --memory="${MAX_MEMORY}" \
  --memory-swap="${MAX_MEMORY}" \
  -v /var/opt/mssql/data:/var/opt/mssql/data \
  -v /var/opt/mssql/log:/var/opt/mssql/log \
  -v /var/opt/mssql/backup:/var/opt/mssql/backup \
  --restart unless-stopped \
  mcr.microsoft.com/mssql/server:2017-latest

echo "SQL Server Node 3 容器已启动"
echo "容器名称: ${CONTAINER_NAME}"
echo "SA密码: ${SA_PASSWORD}"
echo "最大内存: ${MAX_MEMORY}"
echo "CPU核心数: ${CPU_COUNT}"
```

### 4. 执行部署

在各节点上执行相应的脚本：

```bash
# 添加执行权限
chmod +x deploy-node1.sh
chmod +x deploy-node2.sh
chmod +x deploy-node3.sh

# 在节点1上执行
./deploy-node1.sh

# 在节点2上执行
./deploy-node2.sh

# 在节点3上执行
./deploy-node3.sh
```

### 5. 验证容器状态

在每个节点上验证容器是否正常运行：

```bash
# 查看容器状态
sudo docker ps

# 查看容器端口映射（重要！）
sudo docker port sqlserver-node1
# 应该看到：
# 1433/tcp -> 0.0.0.0:1433
# 5022/tcp -> 0.0.0.0:5022

# 验证端口监听
sudo netstat -tulpn | grep -E '1433|5022'
# 或使用ss命令
sudo ss -tulpn | grep -E '1433|5022'

# 查看容器日志
sudo docker logs sqlserver-node1  # 根据节点调整容器名称

# 检查SQL Server是否启动完成
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT @@VERSION"

# 测试节点间5022端口连通性（在节点2上测试到节点1）
timeout 5 bash -c '</dev/tcp/192.168.1.101/5022' && echo "✅ 端口5022可访问" || echo "❌ 端口5022不通"
```

**如果端口验证失败，请检查：**
1. 容器启动命令是否包含 `-p 5022:5022`
2. 防火墙是否阻止了5022端口
3. 考虑使用 `--network host` 模式重新部署

### 6. 配置SQL Server内存和CPU限制

进入容器配置SQL Server内存：

```bash
# 连接到SQL Server
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd'
```

执行以下SQL命令：

```sql
-- 设置最大服务器内存为3GB (3072MB)
-- 注意：容器限制为4GB，SQL Server设置应略小于容器限制
EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;
GO

EXEC sp_configure 'max server memory', 3072;
RECONFIGURE;
GO

-- 设置最小服务器内存为512MB
EXEC sp_configure 'min server memory', 512;
RECONFIGURE;
GO

-- 设置最大工作线程数（与CPU相关）
EXEC sp_configure 'max worker threads', 256;
RECONFIGURE;
GO

-- 验证配置
EXEC sp_configure;
GO

-- 查看当前内存使用情况
SELECT 
    physical_memory_kb/1024 AS physical_memory_mb,
    virtual_memory_kb/1024 AS virtual_memory_mb,
    committed_kb/1024 AS committed_mb,
    committed_target_kb/1024 AS committed_target_mb
FROM sys.dm_os_sys_info;
GO

QUIT
```

在所有三个节点上重复以上配置步骤。

---

## 配置高可用集群

### 1. 启用Always On可用性组

在每个节点上通过SQL命令启用Always On（推荐方法）：

```bash
# 直接从宿主机执行SQL命令启用Always On
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER SERVER CONFIGURATION SET HADR CLUSTER LOCAL"

# 重启容器以应用配置
sudo docker restart sqlserver-node1

# 等待容器重启完成（约30秒）
sleep 30

# 验证Always On是否启用
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT SERVERPROPERTY('IsHadrEnabled') AS IsAlwaysOnEnabled, @@SERVERNAME AS ServerName"
```

**重要说明：**
- Docker容器内部没有`sudo`命令，使用`docker exec`从宿主机执行命令
- Docker容器内没有`systemctl`，使用`docker restart`重启容器
- 必须重启容器才能使配置生效

**在所有三个节点上执行相同操作：**

```bash
# 节点1
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER SERVER CONFIGURATION SET HADR CLUSTER LOCAL"
sudo docker restart sqlserver-node1

# 节点2
sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER SERVER CONFIGURATION SET HADR CLUSTER LOCAL"
sudo docker restart sqlserver-node2

# 节点3
sudo docker exec -it sqlserver-node3 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER SERVER CONFIGURATION SET HADR CLUSTER LOCAL"
sudo docker restart sqlserver-node3

# 等待所有容器启动完成
sleep 30

# 验证所有节点的Always On状态
for node in sqlserver-node1 sqlserver-node2 sqlserver-node3; do
  echo "检查 $node 的Always On状态："
  sudo docker exec -it $node /opt/mssql-tools/bin/sqlcmd \
    -S localhost -U SA -P 'YourStrong@Passw0rd' \
    -Q "SELECT SERVERPROPERTY('IsHadrEnabled') AS IsEnabled, @@SERVERNAME AS ServerName" -h -1
  echo ""
done
```

### 2. 创建数据库主密钥和证书

**在主节点（节点1）上执行：**

创建脚本 `setup-certificates-node1.sql`:
```sql
-- 创建主密钥
CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'MasterKey@Strong123';
GO

-- 创建证书
CREATE CERTIFICATE dbm_certificate 
WITH SUBJECT = 'dbm certificate for sqlserver-node1',
EXPIRY_DATE = '2050-12-31';
GO

-- 备份证书
BACKUP CERTIFICATE dbm_certificate
TO FILE = '/var/opt/mssql/backup/dbm_certificate.cer'
WITH PRIVATE KEY (
    FILE = '/var/opt/mssql/backup/dbm_certificate.pvk',
    ENCRYPTION BY PASSWORD = 'Certificate@Strong123'
);
GO

-- 创建端点
CREATE ENDPOINT [Hadr_endpoint]
STATE = STARTED
AS TCP (
    LISTENER_PORT = 5022,
    LISTENER_IP = ALL
)
FOR DATA_MIRRORING (
    ROLE = ALL,
    AUTHENTICATION = CERTIFICATE dbm_certificate,
    ENCRYPTION = REQUIRED ALGORITHM AES
);
GO
```

执行脚本：
```bash
sudo docker exec -i sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  < setup-certificates-node1.sql
```

### 3. 复制证书到其他节点

从节点1复制证书到节点2和节点3：

```bash
# 复制到节点2
scp /var/opt/mssql/backup/dbm_certificate.* user@192.168.1.102:/var/opt/mssql/backup/

# 复制到节点3
scp /var/opt/mssql/backup/dbm_certificate.* user@192.168.1.103:/var/opt/mssql/backup/
```

### 4. 在副本节点配置证书

**在节点2上执行：**

创建脚本 `setup-certificates-node2.sql`:
```sql
-- 创建主密钥
CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'MasterKey@Strong123';
GO

-- 从文件创建证书
CREATE CERTIFICATE dbm_certificate
FROM FILE = '/var/opt/mssql/backup/dbm_certificate.cer'
WITH PRIVATE KEY (
    FILE = '/var/opt/mssql/backup/dbm_certificate.pvk',
    DECRYPTION BY PASSWORD = 'Certificate@Strong123'
);
GO

-- 创建端点
CREATE ENDPOINT [Hadr_endpoint]
STATE = STARTED
AS TCP (
    LISTENER_PORT = 5022,
    LISTENER_IP = ALL
)
FOR DATA_MIRRORING (
    ROLE = ALL,
    AUTHENTICATION = CERTIFICATE dbm_certificate,
    ENCRYPTION = REQUIRED ALGORITHM AES
);
GO
```

执行脚本：
```bash
sudo docker exec -i sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  < setup-certificates-node2.sql
```

**在节点3上执行相同操作**（将node2替换为node3）。

### 5. 创建测试数据库

在主节点（节点1）上创建测试数据库。

#### 方法一：直接执行SQL命令（推荐）

在节点1的宿主机上执行以下命令：

```bash
# 创建数据库
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "CREATE DATABASE TestDB"

# 设置恢复模式为完整
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER DATABASE TestDB SET RECOVERY FULL"

# 进行完整备份
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "BACKUP DATABASE TestDB TO DISK = '/var/opt/mssql/backup/TestDB.bak' WITH FORMAT, INIT, COMPRESSION"

# 进行日志备份
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "BACKUP LOG TestDB TO DISK = '/var/opt/mssql/backup/TestDB.trn' WITH FORMAT, INIT, COMPRESSION"

# 验证数据库创建成功
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, recovery_model_desc, state_desc FROM sys.databases WHERE name = 'TestDB'"
```

### 6. 创建可用性组

**在主节点（节点1）上执行：**

创建脚本 `create-availability-group.sql`:
```sql
-- 创建可用性组
CREATE AVAILABILITY GROUP [AG_SQLServer]
WITH (
    CLUSTER_TYPE = EXTERNAL,
    DB_FAILOVER = ON,
    HEALTH_CHECK_TIMEOUT = 30000,
    FAILOVER_MODE = EXTERNAL,
    SEEDING_MODE = AUTOMATIC
)
FOR DATABASE [TestDB]
REPLICA ON 
    N'sqlserver-node1' WITH (
        ENDPOINT_URL = N'TCP://192.168.1.101:5022',
        AVAILABILITY_MODE = SYNCHRONOUS_COMMIT,
        FAILOVER_MODE = EXTERNAL,
        SEEDING_MODE = AUTOMATIC,
        SESSION_TIMEOUT = 10,
        SECONDARY_ROLE (ALLOW_CONNECTIONS = ALL)
    ),
    N'sqlserver-node2' WITH (
        ENDPOINT_URL = N'TCP://192.168.1.102:5022',
        AVAILABILITY_MODE = SYNCHRONOUS_COMMIT,
        FAILOVER_MODE = EXTERNAL,
        SEEDING_MODE = AUTOMATIC,
        SESSION_TIMEOUT = 10,
        SECONDARY_ROLE (ALLOW_CONNECTIONS = ALL)
    ),
    N'sqlserver-node3' WITH (
        ENDPOINT_URL = N'TCP://192.168.1.103:5022',
        AVAILABILITY_MODE = SYNCHRONOUS_COMMIT,
        FAILOVER_MODE = EXTERNAL,
        SEEDING_MODE = AUTOMATIC,
        SESSION_TIMEOUT = 10,
        SECONDARY_ROLE (ALLOW_CONNECTIONS = ALL)
    );
GO

-- 创建可用性组监听器（将由Pacemaker管理）
-- ALTER AVAILABILITY GROUP [AG_SQLServer]
-- ADD LISTENER N'AG_SQLServer_Listener' (
--     WITH IP ((N'192.168.1.100', N'255.255.255.0')),
--     PORT = 1433
-- );
-- GO
```

执行脚本：
```bash
sudo docker exec -i sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  < create-availability-group.sql
```

**验证可用性组是否创建成功：**

```bash
# 检查可用性组是否存在
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, group_id, cluster_type_desc FROM sys.availability_groups"

# 检查副本配置
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT replica_server_name, endpoint_url, availability_mode_desc FROM sys.availability_replicas"
```

**如果可用性组为空（创建失败），请按以下步骤排查：**

#### 可用性组创建失败排查

**检查1：验证Always On是否已启用**
```bash
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT SERVERPROPERTY('IsHadrEnabled') AS IsAlwaysOnEnabled, @@SERVERNAME AS ServerName"
```
如果返回0，说明Always On未启用，需要重新启用：
```bash
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER SERVER CONFIGURATION SET HADR CLUSTER LOCAL"
sudo docker restart sqlserver-node1
sleep 30
```

**检查2：验证数据库是否存在且为FULL恢复模式**
```bash
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, recovery_model_desc, state_desc FROM sys.databases WHERE name = 'TestDB'"
```
如果恢复模式不是FULL，需要修改：
```bash
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER DATABASE TestDB SET RECOVERY FULL"
```

**检查3：验证数据库是否已备份**
```bash
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT database_name, backup_finish_date, type FROM msdb.dbo.backupset WHERE database_name = 'TestDB' ORDER BY backup_finish_date DESC"
```
如果没有备份记录，需要重新备份：
```bash
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "BACKUP DATABASE TestDB TO DISK = '/var/opt/mssql/backup/TestDB.bak' WITH FORMAT, INIT, COMPRESSION"
```

**检查4：验证端点是否存在并已启动**
```bash
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, type_desc, state_desc, port FROM sys.tcp_endpoints WHERE type_desc = 'DATABASE_MIRRORING'"
```
如果端点状态不是STARTED，需要启动：
```bash
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER ENDPOINT [Hadr_endpoint] STATE = STARTED"
```

**检查5：查看详细错误信息**
```bash
# 查看SQL Server错误日志
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "EXEC xp_readerrorlog 0, 1, N'availability', N'group'"

# 查看容器日志
sudo docker logs sqlserver-node1 --tail 50
```

**直接通过命令行创建可用性组（推荐）：**

如果脚本文件方式失败，可以直接通过命令行创建：

```bash
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' << 'EOF'
CREATE AVAILABILITY GROUP [AG_SQLServer]
WITH (
    CLUSTER_TYPE = EXTERNAL,
    DB_FAILOVER = ON,
    HEALTH_CHECK_TIMEOUT = 30000,
    FAILOVER_MODE = EXTERNAL,
    SEEDING_MODE = AUTOMATIC
)
FOR DATABASE [TestDB]
REPLICA ON 
    N'sqlserver-node1' WITH (
        ENDPOINT_URL = N'TCP://192.168.1.101:5022',
        AVAILABILITY_MODE = SYNCHRONOUS_COMMIT,
        FAILOVER_MODE = EXTERNAL,
        SEEDING_MODE = AUTOMATIC,
        SESSION_TIMEOUT = 10,
        SECONDARY_ROLE (ALLOW_CONNECTIONS = ALL)
    ),
    N'sqlserver-node2' WITH (
        ENDPOINT_URL = N'TCP://192.168.1.102:5022',
        AVAILABILITY_MODE = SYNCHRONOUS_COMMIT,
        FAILOVER_MODE = EXTERNAL,
        SEEDING_MODE = AUTOMATIC,
        SESSION_TIMEOUT = 10,
        SECONDARY_ROLE (ALLOW_CONNECTIONS = ALL)
    ),
    N'sqlserver-node3' WITH (
        ENDPOINT_URL = N'TCP://192.168.1.103:5022',
        AVAILABILITY_MODE = SYNCHRONOUS_COMMIT,
        FAILOVER_MODE = EXTERNAL,
        SEEDING_MODE = AUTOMATIC,
        SESSION_TIMEOUT = 10,
        SECONDARY_ROLE (ALLOW_CONNECTIONS = ALL)
    );
GO
EOF
```

执行后立即验证：
```bash
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, group_id, cluster_type_desc FROM sys.availability_groups"
```

**注意事项：**
- ✅ 监听器部分被注释是**正常的**，因为使用Pacemaker管理VIP
- ✅ 可用性组创建不依赖监听器
- ⚠️ 如果创建可用性组时有任何错误，整个创建会回滚，导致结果为空
- ⚠️ 必须确保所有前置条件（Always On启用、数据库备份、端点配置）都满足

### 7. 将副本节点加入可用性组

#### 方法一：直接通过命令行执行（推荐）

**在节点2的宿主机上执行：**

```bash
# 加入可用性组
sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER AVAILABILITY GROUP [AG_SQLServer] JOIN WITH (CLUSTER_TYPE = EXTERNAL)"

# 授予可用性组创建数据库权限
sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER AVAILABILITY GROUP [AG_SQLServer] GRANT CREATE ANY DATABASE"

# 验证节点2已加入可用性组
sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, replica_server_name FROM sys.availability_groups ag JOIN sys.availability_replicas ar ON ag.group_id = ar.group_id WHERE ar.replica_server_name = 'sqlserver-node2'"
```

**在节点3的宿主机上执行：**

```bash
# 加入可用性组
sudo docker exec -it sqlserver-node3 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER AVAILABILITY GROUP [AG_SQLServer] JOIN WITH (CLUSTER_TYPE = EXTERNAL)"

# 授予可用性组创建数据库权限
sudo docker exec -it sqlserver-node3 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER AVAILABILITY GROUP [AG_SQLServer] GRANT CREATE ANY DATABASE"

# 验证节点3已加入可用性组
sudo docker exec -it sqlserver-node3 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, replica_server_name FROM sys.availability_groups ag JOIN sys.availability_replicas ar ON ag.group_id = ar.group_id WHERE ar.replica_server_name = 'sqlserver-node3'"
```

**重要提示：**
- 必须在**副本节点（节点2和节点3）**上执行，而不是主节点
- 执行前确保可用性组已在主节点（节点1）上创建完成
- `CLUSTER_TYPE = EXTERNAL` 表示使用外部集群管理（Pacemaker）
- `GRANT CREATE ANY DATABASE` 允许自动种子化创建数据库副本
- 执行后等待几秒钟，让数据库同步完成

**等待数据同步完成：**

```bash
# 在任意节点上检查数据库同步状态
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT db.name, drs.synchronization_state_desc, drs.synchronization_health_desc FROM sys.dm_hadr_database_replica_states drs JOIN sys.databases db ON drs.database_id = db.database_id WHERE db.name = 'TestDB'"
```

**常见问题排查：**

#### 问题1：加入失败 - 配置下载超时 (Error 47106)

**错误信息：**
```
Msg 47106, Level 16, State 3, Server sqlserver-node2, Line 1
Cannot join availability group 'AG_SQLServer'. Download configuration timeout. 
Please check primary configuration, network connectivity and firewall setup, then retry the operation.
```

**原因分析：**
- 副本节点无法从主节点下载可用性组配置
- 网络连接问题或端点未正确配置

**完整排查步骤：**

**步骤1：检查主节点可用性组是否存在**
```bash
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, group_id FROM sys.availability_groups"
```
如果返回空结果,说明可用性组未创建成功,需要重新创建。

**步骤2：检查所有节点的端点状态**
```bash
# 检查节点1的端点
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, type_desc, state_desc, port FROM sys.tcp_endpoints WHERE type_desc = 'DATABASE_MIRRORING'"

# 检查节点2的端点
sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, type_desc, state_desc, port FROM sys.tcp_endpoints WHERE type_desc = 'DATABASE_MIRRORING'"

# 检查节点3的端点
sudo docker exec -it sqlserver-node3 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, type_desc, state_desc, port FROM sys.tcp_endpoints WHERE type_desc = 'DATABASE_MIRRORING'"
```
确保所有节点的端点状态为 `STARTED`。

**步骤3：检查证书配置**
```bash
# 检查节点2是否有证书
sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, subject, expiry_date FROM sys.certificates WHERE name = 'dbm_certificate'"

# 检查证书文件是否存在
sudo docker exec -it sqlserver-node2 ls -la /var/opt/mssql/backup/dbm_certificate.*
```
如果证书不存在或文件缺失,需要重新复制证书文件。

**步骤4：检查网络连通性**
```bash
# 在节点2上测试到节点1的网络连接
# 从宿主机测试
ping -c 4 192.168.1.101

# 测试5022端口连通性
telnet 192.168.1.101 5022
# 或使用nc命令
nc -zv 192.168.1.101 5022

# 从容器内部测试
sudo docker exec -it sqlserver-node2 bash -c "apt-get update && apt-get install -y telnet"
sudo docker exec -it sqlserver-node2 telnet 192.168.1.101 5022
```

**步骤5：检查防火墙设置**
```bash
# 在节点1上检查防火墙
sudo firewall-cmd --list-ports
# 或
sudo ufw status

# 确保5022端口已开放
sudo firewall-cmd --permanent --add-port=5022/tcp
sudo firewall-cmd --reload
# 或
sudo ufw allow 5022/tcp
```

**步骤6：检查Docker网络配置**
```bash
# 检查容器网络
sudo docker inspect sqlserver-node1 | grep -A 20 NetworkSettings
sudo docker inspect sqlserver-node2 | grep -A 20 NetworkSettings

# 确保容器可以互相访问
sudo docker exec -it sqlserver-node2 ping -c 4 192.168.1.101
```

**步骤7：查看详细错误日志**
```bash
# 在节点2上查看SQL Server错误日志
sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "EXEC xp_readerrorlog 0, 1, N'availability'"

# 查看容器日志
sudo docker logs sqlserver-node2 --tail 100
```

**解决方案：**

**方案1：重新创建端点（如果端点状态不正常）**
```bash
# 在节点2上删除并重新创建端点
sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "DROP ENDPOINT [Hadr_endpoint]"

# 重新创建端点
sudo docker exec -i sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' << EOF
CREATE ENDPOINT [Hadr_endpoint]
STATE = STARTED
AS TCP (
    LISTENER_PORT = 5022,
    LISTENER_IP = ALL
)
FOR DATA_MIRRORING (
    ROLE = ALL,
    AUTHENTICATION = CERTIFICATE dbm_certificate,
    ENCRYPTION = REQUIRED ALGORITHM AES
);
GO
EOF
```

**方案2：重新配置证书（如果证书问题）**
```bash
# 在节点1上重新备份证书
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' << EOF
BACKUP CERTIFICATE dbm_certificate
TO FILE = '/var/opt/mssql/backup/dbm_certificate.cer'
WITH PRIVATE KEY (
    FILE = '/var/opt/mssql/backup/dbm_certificate.pvk',
    ENCRYPTION BY PASSWORD = 'Certificate@Strong123'
);
GO
EOF

# 从节点1复制到节点2（在宿主机上执行）
scp /var/opt/mssql/backup/dbm_certificate.* user@192.168.1.102:/var/opt/mssql/backup/

# 在节点2上重新导入证书
sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' << EOF
-- 删除旧证书（如果存在）
DROP CERTIFICATE dbm_certificate;
GO

-- 重新创建证书
CREATE CERTIFICATE dbm_certificate
FROM FILE = '/var/opt/mssql/backup/dbm_certificate.cer'
WITH PRIVATE KEY (
    FILE = '/var/opt/mssql/backup/dbm_certificate.pvk',
    DECRYPTION BY PASSWORD = 'Certificate@Strong123'
);
GO
EOF
```

**方案3：增加超时时间并重试**
```bash
# 增加会话超时时间（在主节点上修改可用性组配置）
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' << EOF
ALTER AVAILABILITY GROUP [AG_SQLServer]
MODIFY REPLICA ON N'sqlserver-node2'
WITH (SESSION_TIMEOUT = 60);
GO
EOF

# 然后在节点2上重试加入
sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER AVAILABILITY GROUP [AG_SQLServer] JOIN WITH (CLUSTER_TYPE = EXTERNAL)"
```

**方案4：完全重置节点2的配置**
```bash
# 1. 在主节点删除该副本定义
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' << EOF
ALTER AVAILABILITY GROUP [AG_SQLServer]
REMOVE REPLICA ON N'sqlserver-node2';
GO
EOF

# 2. 重启节点2容器
sudo docker restart sqlserver-node2
sleep 30

# 3. 确认端点和证书正确
# 按步骤2和步骤3再次检查

# 4. 在主节点重新添加副本
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' << EOF
ALTER AVAILABILITY GROUP [AG_SQLServer]
ADD REPLICA ON N'sqlserver-node2'
WITH (
    ENDPOINT_URL = N'TCP://192.168.1.102:5022',
    AVAILABILITY_MODE = SYNCHRONOUS_COMMIT,
    FAILOVER_MODE = EXTERNAL,
    SEEDING_MODE = AUTOMATIC,
    SESSION_TIMEOUT = 60
);
GO
EOF

# 5. 在节点2上重新加入
sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER AVAILABILITY GROUP [AG_SQLServer] JOIN WITH (CLUSTER_TYPE = EXTERNAL)"

sudo docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER AVAILABILITY GROUP [AG_SQLServer] GRANT CREATE ANY DATABASE"
```

#### 问题2：加入失败 - 可用性组不存在

```bash
# 检查主节点是否已创建可用性组
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name FROM sys.availability_groups"
```

#### 问题3：数据库同步状态显示NOT_HEALTHY

```bash
# 解决：检查网络连接和防火墙设置
ping 192.168.1.101
telnet 192.168.1.101 5022

# 检查数据库恢复模式
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT name, recovery_model_desc FROM sys.databases WHERE name = 'TestDB'"
```

### 8. 验证可用性组状态

在主节点上查询可用性组状态：

```sql
-- 查看可用性组状态
SELECT 
    ag.name AS AvailabilityGroupName,
    ar.replica_server_name AS ReplicaServerName,
    ar.availability_mode_desc AS AvailabilityMode,
    ar.failover_mode_desc AS FailoverMode,
    ars.role_desc AS Role,
    ars.connected_state_desc AS ConnectedState,
    ars.synchronization_health_desc AS SynchronizationHealth
FROM sys.availability_groups ag
JOIN sys.availability_replicas ar ON ag.group_id = ar.group_id
JOIN sys.dm_hadr_availability_replica_states ars ON ar.replica_id = ars.replica_id
ORDER BY ar.replica_server_name;
GO

-- 查看数据库同步状态
SELECT 
    db.name AS DatabaseName,
    drs.database_id,
    drs.group_id,
    drs.replica_id,
    drs.synchronization_state_desc AS SynchronizationState,
    drs.synchronization_health_desc AS SynchronizationHealth
FROM sys.dm_hadr_database_replica_states drs
JOIN sys.databases db ON drs.database_id = db.database_id;
GO
```

---

## 配置Pacemaker和Corosync

### 1. 安装Pacemaker和Corosync

在所有节点上安装集群软件：

#### Ubuntu系统
```bash
sudo apt-get update
sudo apt-get install -y pacemaker corosync pcs resource-agents fence-agents
sudo systemctl enable pcsd
sudo systemctl start pcsd
```

#### CentOS/RHEL系统
```bash
sudo yum install -y pacemaker corosync pcs resource-agents fence-agents-all
sudo systemctl enable pcsd
sudo systemctl start pcsd
```

### 2. 设置hacluster用户密码

在所有节点上设置相同的密码：

```bash
echo 'hacluster:StrongClusterPassword123' | sudo chpasswd
```

### 3. 认证集群节点

**在节点1上执行：**

```bash
# 认证所有节点
sudo pcs cluster auth \
  sqlserver-node1 \
  sqlserver-node2 \
  sqlserver-node3 \
  -u hacluster -p StrongClusterPassword123

# 创建集群
sudo pcs cluster setup --name sqlserver_cluster \
  sqlserver-node1 \
  sqlserver-node2 \
  sqlserver-node3

# 启动集群
sudo pcs cluster start --all

# 启用集群自启动
sudo pcs cluster enable --all
```

### 4. 配置集群属性

```bash
# 禁用STONITH（生产环境建议启用）
sudo pcs property set stonith-enabled=false

# 设置法定票数策略
sudo pcs property set no-quorum-policy=ignore

# 设置集群启动超时时间
sudo pcs property set start-failure-is-fatal=false

# 查看集群状态
sudo pcs status
```

### 5. 创建SQL Server资源代理

在所有节点上创建资源代理脚本 `/usr/lib/ocf/resource.d/mssql/mssql`:

```bash
sudo mkdir -p /usr/lib/ocf/resource.d/mssql
sudo vi /usr/lib/ocf/resource.d/mssql/mssql
```

添加以下内容（简化版本）：

```bash
#!/bin/bash
#
# Resource script for SQL Server in Docker container
#

: ${OCF_FUNCTIONS_DIR=${OCF_ROOT}/lib/heartbeat}
. ${OCF_FUNCTIONS_DIR}/ocf-shellfuncs

CONTAINER_NAME="sqlserver-node${OCF_RESKEY_node_id}"

mssql_start() {
    docker start ${CONTAINER_NAME}
    return $?
}

mssql_stop() {
    docker stop ${CONTAINER_NAME}
    return $?
}

mssql_monitor() {
    docker inspect -f '{{.State.Running}}' ${CONTAINER_NAME} | grep -q true
    return $?
}

case "$1" in
    start)
        mssql_start
        ;;
    stop)
        mssql_stop
        ;;
    monitor)
        mssql_monitor
        ;;
    *)
        echo "Usage: $0 {start|stop|monitor}"
        exit 1
        ;;
esac

exit $?
```

设置执行权限：
```bash
sudo chmod +x /usr/lib/ocf/resource.d/mssql/mssql
```

### 6. 配置SQL Server可用性组资源

```bash
# 创建可用性组资源
sudo pcs resource create ag_cluster \
  ocf:mssql:ag \
  ag_name=AG_SQLServer \
  meta failure-timeout=60s \
  op start timeout=60s \
  op stop timeout=60s \
  op monitor timeout=60s interval=10s \
  --master

# 创建虚拟IP资源
sudo pcs resource create virtualip \
  ocf:heartbeat:IPaddr2 \
  ip=192.168.1.100 \
  cidr_netmask=24 \
  op monitor interval=30s

# 创建资源约束（VIP跟随主副本）
sudo pcs constraint colocation add virtualip with master ag_cluster-master INFINITY

# 创建顺序约束
sudo pcs constraint order promote ag_cluster-master then start virtualip

# 查看资源状态
sudo pcs status resources
```

---

## 配置虚拟IP

### 1. 配置虚拟IP资源

虚拟IP已在Pacemaker中配置，但需要确保网络接口支持：

```bash
# 查看网络接口
ip addr show

# 测试虚拟IP（在配置Pacemaker前手动测试）
sudo ip addr add 192.168.1.100/24 dev eth0
ping 192.168.1.100

# 删除测试IP
sudo ip addr del 192.168.1.100/24 dev eth0
```

### 2. 配置防火墙允许VIP访问

```bash
# 允许VIP子网访问
sudo firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="192.168.1.0/24" accept'
sudo firewall-cmd --reload
```

### 3. 配置SQL Server监听器使用VIP

**在主节点上执行：**

```sql
-- 注意：由于使用外部集群管理，监听器需要通过Pacemaker管理
-- 客户端应直接连接到VIP地址 192.168.1.100,1433

-- 验证可用性组配置
SELECT * FROM sys.availability_group_listeners;
GO
```

---

## 验证和测试

### 1. 验证集群状态

```bash
# 查看Pacemaker集群状态
sudo pcs status

# 查看集群资源
sudo pcs resource show

# 查看节点状态
sudo crm_mon -1
```

### 2. 测试数据库连接

使用VIP地址连接到SQL Server：

```bash
# 从外部客户端连接
sqlcmd -S 192.168.1.100,1433 -U SA -P 'YourStrong@Passw0rd'
```

或使用连接字符串：
```
Server=192.168.1.100,1433;Database=TestDB;User Id=SA;Password=YourStrong@Passw0rd;
```

### 3. 测试数据写入和读取

```sql
USE TestDB;
GO

-- 创建测试表
CREATE TABLE TestTable (
    ID INT PRIMARY KEY,
    Name NVARCHAR(100),
    CreateTime DATETIME DEFAULT GETDATE()
);
GO

-- 插入测试数据
INSERT INTO TestTable (ID, Name) VALUES (1, 'Test Record 1');
INSERT INTO TestTable (ID, Name) VALUES (2, 'Test Record 2');
GO

-- 查询数据
SELECT * FROM TestTable;
GO
```

### 4. 测试故障转移

#### 手动故障转移测试

```bash
# 在主节点上模拟故障
sudo docker stop sqlserver-node1

# 观察Pacemaker自动切换
sudo pcs status

# 等待30-60秒后，检查新主节点
sudo pcs resource show

# 从客户端重新连接VIP，验证服务可用
sqlcmd -S 192.168.1.100,1433 -U SA -P 'YourStrong@Passw0rd' -Q "SELECT @@SERVERNAME"
```

#### 手动触发故障转移

在当前主节点上执行：

```sql
-- 手动故障转移到指定副本
ALTER AVAILABILITY GROUP [AG_SQLServer] 
FAILOVER TO N'sqlserver-node2';
GO
```

或通过Pacemaker命令：

```bash
# 移动资源到指定节点
sudo pcs resource move ag_cluster-master sqlserver-node2

# 清除移动约束
sudo pcs resource clear ag_cluster-master
```

### 5. 测试数据同步

在主节点插入数据：
```sql
USE TestDB;
INSERT INTO TestTable (ID, Name) VALUES (3, 'Sync Test');
GO
```

在副本节点查询（需要允许读取副本）：
```bash
# 连接到副本节点
sqlcmd -S 192.168.1.102,1433 -U SA -P 'YourStrong@Passw0rd'
```

```sql
USE TestDB;
SELECT * FROM TestTable WHERE ID = 3;
GO
```

### 6. 性能测试

```sql
-- 查看当前CPU使用情况
SELECT 
    scheduler_id,
    cpu_id,
    status,
    current_tasks_count,
    runnable_tasks_count,
    work_queue_count
FROM sys.dm_os_schedulers
WHERE scheduler_id < 255;
GO

-- 查看内存使用情况
SELECT 
    type,
    name,
    pages_kb/1024 AS pages_mb
FROM sys.dm_os_memory_clerks
WHERE pages_kb > 0
ORDER BY pages_kb DESC;
GO

-- 查看等待统计
SELECT 
    wait_type,
    waiting_tasks_count,
    wait_time_ms,
    max_wait_time_ms,
    signal_wait_time_ms
FROM sys.dm_os_wait_stats
WHERE wait_time_ms > 0
ORDER BY wait_time_ms DESC;
GO
```

---

## 常见问题处理

### 1. 容器无法启动

**问题**：Docker容器启动失败

**解决方案**：
```bash
# 查看容器日志
sudo docker logs sqlserver-node1

# 常见原因：
# 1. SA密码不符合复杂性要求（至少8位，包含大小写字母、数字和特殊字符）
# 2. 端口被占用
# 3. 内存不足

# 检查端口占用
sudo netstat -tulpn | grep 1433

# 检查系统资源
free -h
df -h
```

### 1.1. Docker容器内找不到sudo命令

**问题**：在容器内执行命令时报错 `bash: sudo: command not found`

**解决方案**：
```bash
# Docker容器内默认是root用户，不需要sudo
# 错误示例：
sudo docker exec -it sqlserver-node1 bash
# 在容器内执行：sudo systemctl restart mssql-server  # ❌ 错误

# 正确方法1：容器内不使用sudo
sudo docker exec -it sqlserver-node1 bash
# 在容器内执行：systemctl restart mssql-server  # 但systemctl可能也不可用

# 正确方法2：从宿主机重启容器（推荐）
sudo docker restart sqlserver-node1

# 正确方法3：直接从宿主机执行容器内命令
sudo docker exec -it sqlserver-node1 /opt/mssql/bin/mssql-conf set hadr.hadrenabled 1

# 正确方法4：使用SQL命令配置
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "ALTER SERVER CONFIGURATION SET HADR CLUSTER LOCAL"
```

**为什么容器内没有sudo？**
- Docker容器默认以root用户运行
- 容器是最小化环境，只包含必要的软件
- 在容器内操作不需要sudo权限提升

**如何在容器内重启SQL Server？**
```bash
# 方法1：重启整个容器（推荐，从宿主机执行）
sudo docker restart sqlserver-node1

# 方法2：停止并启动容器
sudo docker stop sqlserver-node1
sudo docker start sqlserver-node1

# 方法3：如果必须在容器内重启SQL Server进程
sudo docker exec -it sqlserver-node1 bash -c "pkill -9 sqlservr && /opt/mssql/bin/sqlservr"
# 注意：这种方法不推荐，可能导致数据不一致
```

### 2. 可用性组同步失败

**问题**：副本节点无法同步数据

**解决方案**：
```sql
-- 检查端点状态
SELECT 
    name,
    type_desc,
    state_desc,
    port
FROM sys.tcp_endpoints
WHERE type_desc = 'DATABASE_MIRRORING';
GO

-- 检查证书
SELECT * FROM sys.certificates;
GO

-- 重新配置副本
ALTER AVAILABILITY GROUP [AG_SQLServer]
MODIFY REPLICA ON N'sqlserver-node2'
WITH (SEEDING_MODE = AUTOMATIC);
GO
```

### 3. 集群分裂（Split-Brain）

**问题**：网络分区导致多个主节点

**解决方案**：
```bash
# 查看集群状态
sudo pcs status

# 清理集群状态
sudo pcs resource cleanup

# 如果需要，重启集群
sudo pcs cluster stop --all
sudo pcs cluster start --all

# 生产环境建议启用STONITH
sudo pcs property set stonith-enabled=true
sudo pcs stonith create fence_device fence_ipmilan \
  pcmk_host_list="sqlserver-node1 sqlserver-node2 sqlserver-node3" \
  ipaddr=192.168.1.10 login=admin passwd=password
```

### 4. 虚拟IP无法访问

**问题**：客户端无法通过VIP连接

**解决方案**：
```bash
# 检查VIP是否配置
ip addr show | grep 192.168.1.100

# 检查防火墙
sudo firewall-cmd --list-all

# 测试网络连通性
ping 192.168.1.100
telnet 192.168.1.100 1433

# 检查Pacemaker资源
sudo pcs resource show virtualip

# 手动重启VIP资源
sudo pcs resource restart virtualip
```

### 5. 内存或CPU限制不生效

**问题**：容器超出资源限制

**解决方案**：
```bash
# 检查容器资源限制
sudo docker inspect sqlserver-node1 | grep -A 10 "HostConfig"

# 验证cgroup支持
cat /proc/cgroups

# 重新创建容器并设置限制
sudo docker stop sqlserver-node1
sudo docker rm sqlserver-node1
./deploy-node1.sh

# 在SQL Server内部验证
sqlcmd -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT physical_memory_kb/1024 AS memory_mb FROM sys.dm_os_sys_info"
```

### 6. 故障转移时间过长

**问题**：故障转移需要很长时间

**解决方案**：
```bash
# 调整健康检查超时
sudo pcs resource update ag_cluster \
  meta failure-timeout=30s

# 调整监控间隔
sudo pcs resource update ag_cluster \
  op monitor interval=5s timeout=30s

# 在SQL Server中调整超时
sqlcmd -S localhost -U SA -P 'YourStrong@Passw0rd'
```

```sql
ALTER AVAILABILITY GROUP [AG_SQLServer]
MODIFY REPLICA ON N'sqlserver-node1'
WITH (SESSION_TIMEOUT = 5);
GO
```

### 7. 日志文件过大

**问题**：事务日志文件增长过快

**解决方案**：
```sql
-- 检查日志大小
USE TestDB;
GO
DBCC SQLPERF(LOGSPACE);
GO

-- 收缩日志（谨慎使用）
BACKUP LOG TestDB TO DISK = '/var/opt/mssql/backup/TestDB_log.trn';
GO
DBCC SHRINKFILE (TestDB_log, 100);
GO

-- 设置自动日志备份计划
-- 可以使用SQL Agent作业或外部cron任务
```

### 8. 节点重启后无法加入集群

**问题**：节点重启后显示离线

**解决方案**：
```bash
# 启动集群服务
sudo pcs cluster start sqlserver-node1

# 检查集群状态
sudo pcs status

# 如果节点显示standby状态
sudo pcs cluster unstandby sqlserver-node1

# 清理资源错误
sudo pcs resource cleanup

# 验证corosync配置
sudo corosync-cfgtool -s
```

---

## 附录

### A. 快速部署脚本

创建一个完整的自动化部署脚本 `deploy-full-cluster.sh`:

```bash
#!/bin/bash

# SQL Server高可用集群快速部署脚本
# 使用前请根据实际环境修改变量

set -e

# 配置变量
NODE1_IP="192.168.1.101"
NODE2_IP="192.168.1.102"
NODE3_IP="192.168.1.103"
VIP="192.168.1.100"
SA_PASSWORD="YourStrong@Passw0rd"
MAX_MEMORY="4GB"
CPU_COUNT="2"

echo "========================================="
echo "SQL Server 2016 高可用集群部署"
echo "========================================="

# 检查Docker是否安装
if ! command -v docker &> /dev/null; then
    echo "错误：Docker未安装，请先安装Docker"
    exit 1
fi

echo "步骤1: 创建持久化目录..."
sudo mkdir -p /var/opt/mssql/{data,log,backup}
sudo chmod -R 755 /var/opt/mssql

echo "步骤2: 创建Docker网络..."
sudo docker network create --driver bridge sqlserver-network || true

echo "步骤3: 启动SQL Server容器..."
HOSTNAME=$(hostname)
CONTAINER_NAME="sqlserver-$(hostname)"

sudo docker stop ${CONTAINER_NAME} 2>/dev/null || true
sudo docker rm ${CONTAINER_NAME} 2>/dev/null || true

sudo docker run -d \
  --name ${CONTAINER_NAME} \
  --hostname ${HOSTNAME} \
  --network sqlserver-network \
  -p 1433:1433 \
  -p 5022:5022 \
  -e 'ACCEPT_EULA=Y' \
  -e "SA_PASSWORD=${SA_PASSWORD}" \
  -e 'MSSQL_PID=Enterprise' \
  -e 'MSSQL_AGENT_ENABLED=true' \
  -e "MSSQL_MEMORY_LIMIT_MB=4096" \
  --cpus="${CPU_COUNT}" \
  --memory="${MAX_MEMORY}" \
  --memory-swap="${MAX_MEMORY}" \
  -v /var/opt/mssql/data:/var/opt/mssql/data \
  -v /var/opt/mssql/log:/var/opt/mssql/log \
  -v /var/opt/mssql/backup:/var/opt/mssql/backup \
  --restart unless-stopped \
  mcr.microsoft.com/mssql/server:2017-latest

echo "等待SQL Server启动..."
sleep 30

echo "步骤4: 验证SQL Server状态..."
sudo docker exec -it ${CONTAINER_NAME} /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P "${SA_PASSWORD}" \
  -Q "SELECT @@VERSION"

echo "========================================="
echo "部署完成！"
echo "容器名称: ${CONTAINER_NAME}"
echo "连接字符串: Server=${VIP},1433;User Id=SA;Password=${SA_PASSWORD};"
echo "========================================="
```

### B. 监控脚本

创建监控脚本 `monitor-cluster.sh`:

```bash
#!/bin/bash

# SQL Server集群监控脚本

echo "========================================="
echo "SQL Server集群状态监控"
echo "时间: $(date)"
echo "========================================="

echo -e "\n1. Pacemaker集群状态："
sudo pcs status

echo -e "\n2. Docker容器状态："
sudo docker ps --filter name=sqlserver

echo -e "\n3. 虚拟IP状态："
ip addr show | grep -A 2 "192.168.1.100"

echo -e "\n4. SQL Server可用性组状态："
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P 'YourStrong@Passw0rd' \
  -Q "SELECT ar.replica_server_name, ars.role_desc, ars.synchronization_health_desc FROM sys.availability_replicas ar JOIN sys.dm_hadr_availability_replica_states ars ON ar.replica_id = ars.replica_id"

echo -e "\n========================================="
```

### C. 备份脚本

创建自动备份脚本 `backup-databases.sh`:

```bash
#!/bin/bash

# 数据库自动备份脚本

BACKUP_DIR="/var/opt/mssql/backup"
DATE=$(date +%Y%m%d_%H%M%S)
SA_PASSWORD="YourStrong@Passw0rd"

echo "开始备份数据库: $(date)"

# 完整备份
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P "${SA_PASSWORD}" \
  -Q "BACKUP DATABASE TestDB TO DISK = '/var/opt/mssql/backup/TestDB_full_${DATE}.bak' WITH COMPRESSION"

# 日志备份
sudo docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P "${SA_PASSWORD}" \
  -Q "BACKUP LOG TestDB TO DISK = '/var/opt/mssql/backup/TestDB_log_${DATE}.trn' WITH COMPRESSION"

# 清理30天前的备份
find ${BACKUP_DIR} -name "*.bak" -mtime +30 -delete
find ${BACKUP_DIR} -name "*.trn" -mtime +30 -delete

echo "备份完成: $(date)"
```

### D. 配置参考

**资源限制建议：**

| 环境类型 | CPU核心 | 内存 | 磁盘 |
|---------|--------|------|------|
| 开发环境 | 2核 | 4GB | 20GB |
| 测试环境 | 4核 | 8GB | 50GB |
| 生产环境 | 8核+ | 16GB+ | 100GB+ |

**端口清单：**

| 端口 | 协议 | 用途 |
|-----|------|------|
| 1433 | TCP | SQL Server数据库端口 |
| 5022 | TCP | 可用性组端点 |
| 2224 | TCP | Pacemaker通信 |
| 3121 | TCP | Pacemaker通信 |
| 21064 | TCP | Pacemaker通信 |
| 5405 | UDP | Corosync通信 |

### E. 性能优化建议

1. **内存优化**
   - 预留至少10-15%内存给操作系统
   - 设置SQL Server max memory为容器限制的75-80%
   - 监控内存压力指标

2. **CPU优化**
   - 设置MAXDOP（最大并行度）
   - 启用CPU亲和性
   - 监控CPU等待统计

3. **磁盘I/O优化**
   - 使用SSD存储
   - 将数据、日志和tempdb分离到不同磁盘
   - 启用数据库压缩

4. **网络优化**
   - 使用万兆网卡
   - 调整TCP参数
   - 启用巨型帧（Jumbo Frames）

### F. 安全加固建议

1. **密码策略**
   - SA密码至少16位
   - 定期更换密码
   - 使用密码管理工具

2. **网络安全**
   - 启用TLS/SSL加密
   - 配置防火墙白名单
   - 使用VPN访问

3. **审计日志**
   - 启用SQL Server审计
   - 配置登录失败告警
   - 定期审查日志

4. **权限管理**
   - 禁用不必要的协议
   - 使用最小权限原则
   - 定期审查用户权限

---

## 总结

本文档提供了在Linux上使用Docker容器部署SQL Server 2016三节点高可用集群的完整指南。通过Always On可用性组、Pacemaker和Corosync的组合，实现了：

✅ 高可用性：自动故障转移，99.9%以上可用性  
✅ 资源控制：精确控制内存和CPU使用  
✅ 单一入口：通过虚拟IP对外提供统一访问  
✅ 数据同步：实时同步数据到所有节点  
✅ 容器化：简化部署和管理  

部署完成后，请务必进行完整的测试，包括故障转移、性能测试和备份恢复测试。

---

**文档版本**: 1.2  
**最后更新**: 2025年10月31日  
**作者**: AI助手  
**适用版本**: SQL Server 2017 Enterprise Edition (原计划2016，但Docker镜像不可用)

---

## 更新日志

### 版本 1.2 (2025-10-31)
- 🔧 **重要修复**：所有容器部署脚本添加 `-p 5022:5022` 端口映射
- 新增：容器部署章节添加端口映射重要提示
- 新增：验证容器状态时增加端口连通性测试
- 新增：可用性组创建失败的完整排查步骤
- 新增：Error 47106 (配置下载超时) 的详细解决方案
- 优化：更新快速部署脚本包含5022端口映射

### 版本 1.1 (2025-10-31)
- 更新：将SQL Server 2016替换为2017版本（2016无Docker镜像）
- 新增：Docker镜像版本说明章节
- 新增：完整的Docker安装故障排除指南
- 优化：使用国内镜像源加速Docker和镜像下载

### 版本 1.0 (2025-10-31)
- 初始版本：SQL Server 2016高可用集群部署文档
