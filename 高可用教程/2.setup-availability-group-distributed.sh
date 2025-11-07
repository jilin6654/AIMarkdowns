#!/bin/bash
################################################################################
# SQL Server 高可用集群 - 可用性组配置脚本（分布式部署版本）
# 用途: 配置证书、端点、创建可用性组和测试数据库
# 作者: AI助手
# 版本: 2.0
# 日期: 2024
# 说明: 此脚本需要在主节点(Node1)上执行，通过SSH连接到其他节点
################################################################################

set -e  # 遇到错误立即退出

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 日志函数
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_step() {
    echo -e "${BLUE}[STEP]${NC} $1"
}

################################################################################
# 交互式配置向导
################################################################################

echo "=============================================================================="
echo "  SQL Server 高可用集群 - 可用性组配置脚本（分布式版本）"
echo "=============================================================================="
echo ""

log_warn "重要提示："
log_warn "1. 此脚本必须在主节点(Node1)上执行"
log_warn "2. 请确保三个节点都已成功部署并启用Always On"
log_warn "3. 请确保三个节点之间网络互通（1433和5022端口）"
log_warn "4. 请确保主节点可以SSH连接到其他两个节点（建议配置免密登录）"
echo ""

read -p "是否继续? (y/n): " CONTINUE
if [ "$CONTINUE" != "y" ] && [ "$CONTINUE" != "Y" ]; then
    log_error "操作已取消"
    exit 1
fi

echo ""
log_info "开始配置向导，请输入以下信息："
echo ""

# 1. 输入节点信息
log_info "配置节点信息"
while true; do
    read -p "请输入主节点(Node1)的IP地址 (必填, 示例: 192.168.1.101): " NODE1_IP
    if [ -z "$NODE1_IP" ]; then
        log_error "IP地址不能为空"
        continue
    fi
    if [[ $NODE1_IP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
        break
    else
        log_error "无效的IP地址格式"
    fi
done

while true; do
    read -p "请输入从节点2的IP地址 (必填, 示例: 192.168.1.102): " NODE2_IP
    if [ -z "$NODE2_IP" ]; then
        log_error "IP地址不能为空"
        continue
    fi
    if [[ $NODE2_IP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
        break
    else
        log_error "无效的IP地址格式"
    fi
done

while true; do
    read -p "请输入从节点3的IP地址 (必填, 示例: 192.168.1.103): " NODE3_IP
    if [ -z "$NODE3_IP" ]; then
        log_error "IP地址不能为空"
        continue
    fi
    if [[ $NODE3_IP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
        break
    else
        log_error "无效的IP地址格式"
    fi
done

# 2. 输入SSH用户名和密码
echo ""
read -p "请输入SSH用户名 [默认: root]: " SSH_USER
SSH_USER=${SSH_USER:-root}

echo ""
while true; do
    read -sp "请输入SSH密码: " SSH_PASSWORD
    echo ""
    if [ -z "$SSH_PASSWORD" ]; then
        log_error "SSH密码不能为空"
        continue
    fi
    break
done

# 3. 输入SA密码
echo ""
while true; do
    read -sp "请输入SA密码: " SA_PASSWORD
    echo ""
    if [ ${#SA_PASSWORD} -lt 8 ]; then
        log_error "密码长度至少8位"
        continue
    fi
    break
done

# 4. 输入可用性组名称
echo ""
read -p "请输入可用性组名称 [默认: AG_SQLServer]: " INPUT_AG_NAME
AG_NAME=${INPUT_AG_NAME:-AG_SQLServer}

# 5. 输入测试数据库名称
read -p "请输入测试数据库名称 [默认: TestDB]: " INPUT_DB_NAME
DB_NAME=${INPUT_DB_NAME:-TestDB}

# 固定配置
NODE1_NAME="sqlserver-node1"
NODE2_NAME="sqlserver-node2"
NODE3_NAME="sqlserver-node3"
ENDPOINT_PORT="5022"
CERT_EXPORT_PATH="/tmp/sqlcerts"

################################################################################
# 配置确认
################################################################################

echo ""
echo "=============================================================================="
echo "  配置确认"
echo "=============================================================================="
echo "主节点IP: ${NODE1_IP}"
echo "从节点2 IP: ${NODE2_IP}"
echo "从节点3 IP: ${NODE3_IP}"
echo "SSH用户: ${SSH_USER}"
echo "SA密码: ********"
echo "可用性组名称: ${AG_NAME}"
echo "测试数据库名称: ${DB_NAME}"
echo "端点端口: ${ENDPOINT_PORT}"
echo "=============================================================================="
echo ""

read -p "配置正确吗? (y/n): " CONFIRM
if [ "$CONFIRM" != "y" ] && [ "$CONFIRM" != "Y" ]; then
    log_error "操作已取消"
    exit 1
fi

################################################################################
# 检查并安装sshpass工具
################################################################################

echo ""
log_step "检查sshpass工具"

if ! command -v sshpass &> /dev/null; then
    log_warn "sshpass未安装，正在自动安装..."
    
    # 检测系统类型并安装sshpass
    if [ -f /etc/debian_version ]; then
        # Debian/Ubuntu
        sudo apt-get update && sudo apt-get install -y sshpass
    elif [ -f /etc/redhat-release ]; then
        # CentOS/RHEL
        sudo yum install -y sshpass
    else
        log_error "无法自动安装sshpass，请手动安装："
        log_error "Ubuntu/Debian: sudo apt-get install sshpass"
        log_error "CentOS/RHEL: sudo yum install sshpass"
        exit 1
    fi
    
    if command -v sshpass &> /dev/null; then
        log_info "✅ sshpass安装成功"
    else
        log_error "sshpass安装失败"
        exit 1
    fi
else
    log_info "✅ sshpass已安装"
fi

################################################################################
# SSH连接测试
################################################################################

echo ""
log_step "测试SSH连接"

log_info "测试连接到 Node2 (${NODE2_IP})..."
if sshpass -p "${SSH_PASSWORD}" ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "echo 2>&1" >/dev/null 2>&1; then
    log_info "✅ Node2 SSH连接正常"
else
    log_error "❌ 无法SSH连接到 Node2，请检查："
    log_error "1. SSH服务是否启动"
    log_error "2. 用户名和密码是否正确"
    log_error "3. 防火墙是否允许SSH连接"
    exit 1
fi

log_info "测试连接到 Node3 (${NODE3_IP})..."
if sshpass -p "${SSH_PASSWORD}" ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "echo 2>&1" >/dev/null 2>&1; then
    log_info "✅ Node3 SSH连接正常"
else
    log_error "❌ 无法SSH连接到 Node3，请检查SSH配置"
    exit 1
fi

echo ""

################################################################################
# 主程序
################################################################################

echo ""
echo "=============================================================================="
echo "  开始配置可用性组"
echo "=============================================================================="
echo ""

# 创建证书导出目录
mkdir -p ${CERT_EXPORT_PATH}
sudo chmod 777 ${CERT_EXPORT_PATH}

# 在远程节点创建目录
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "mkdir -p ${CERT_EXPORT_PATH} && chmod 777 ${CERT_EXPORT_PATH}"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "mkdir -p ${CERT_EXPORT_PATH} && chmod 777 ${CERT_EXPORT_PATH}"

################################################################################
# 步骤1：在所有节点上创建主密钥和证书
################################################################################

log_step "步骤 1/8: 在所有节点上创建数据库主密钥和证书"

# Node1: 创建主密钥和证书
log_info "在 Node1 上创建主密钥和证书..."
docker exec -i ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "${SA_PASSWORD}" <<EOF
CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'StrongMasterKeyPassword123!';
GO

CREATE CERTIFICATE dbm_certificate WITH SUBJECT = 'dbm';
GO

BACKUP CERTIFICATE dbm_certificate
TO FILE = '/tmp/dbm_certificate.cer'
WITH PRIVATE KEY (
    FILE = '/tmp/dbm_certificate.pvk',
    ENCRYPTION BY PASSWORD = 'CertificatePassword123!'
);
GO
EOF

# 从容器复制证书到宿主机
docker cp ${NODE1_NAME}:/tmp/dbm_certificate.cer ${CERT_EXPORT_PATH}/node1_dbm_certificate.cer
docker cp ${NODE1_NAME}:/tmp/dbm_certificate.pvk ${CERT_EXPORT_PATH}/node1_dbm_certificate.pvk
log_info "✅ Node1 证书创建完成"

# Node2: 通过SSH在远程节点创建主密钥和证书
log_info "在 Node2 上创建主密钥和证书..."
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "docker exec -i ${NODE2_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' <<EOF
CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'StrongMasterKeyPassword123!';
GO

CREATE CERTIFICATE dbm_certificate WITH SUBJECT = 'dbm';
GO

BACKUP CERTIFICATE dbm_certificate
TO FILE = '/tmp/dbm_certificate.cer'
WITH PRIVATE KEY (
    FILE = '/tmp/dbm_certificate.pvk',
    ENCRYPTION BY PASSWORD = 'CertificatePassword123!'
);
GO
EOF"

# 从远程容器复制证书到远程宿主机，再复制到本地
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "docker cp ${NODE2_NAME}:/tmp/dbm_certificate.cer ${CERT_EXPORT_PATH}/node2_dbm_certificate.cer"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "docker cp ${NODE2_NAME}:/tmp/dbm_certificate.pvk ${CERT_EXPORT_PATH}/node2_dbm_certificate.pvk"
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP}:${CERT_EXPORT_PATH}/node2_dbm_certificate.cer ${CERT_EXPORT_PATH}/
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP}:${CERT_EXPORT_PATH}/node2_dbm_certificate.pvk ${CERT_EXPORT_PATH}/
log_info "✅ Node2 证书创建完成"

# Node3: 通过SSH在远程节点创建主密钥和证书
log_info "在 Node3 上创建主密钥和证书..."
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "docker exec -i ${NODE3_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' <<EOF
CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'StrongMasterKeyPassword123!';
GO

CREATE CERTIFICATE dbm_certificate WITH SUBJECT = 'dbm';
GO

BACKUP CERTIFICATE dbm_certificate
TO FILE = '/tmp/dbm_certificate.cer'
WITH PRIVATE KEY (
    FILE = '/tmp/dbm_certificate.pvk',
    ENCRYPTION BY PASSWORD = 'CertificatePassword123!'
);
GO
EOF"

# 从远程容器复制证书到远程宿主机，再复制到本地
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "docker cp ${NODE3_NAME}:/tmp/dbm_certificate.cer ${CERT_EXPORT_PATH}/node3_dbm_certificate.cer"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "docker cp ${NODE3_NAME}:/tmp/dbm_certificate.pvk ${CERT_EXPORT_PATH}/node3_dbm_certificate.pvk"
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP}:${CERT_EXPORT_PATH}/node3_dbm_certificate.cer ${CERT_EXPORT_PATH}/
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP}:${CERT_EXPORT_PATH}/node3_dbm_certificate.pvk ${CERT_EXPORT_PATH}/
log_info "✅ Node3 证书创建完成"

echo ""

################################################################################
# 步骤2：在所有节点之间交换证书
################################################################################

log_step "步骤 2/8: 在所有节点之间交换证书"

# 将证书分发到各个节点
log_info "分发证书到各个节点..."

# Node1 导入 Node2 和 Node3 的证书（本地）
docker cp ${CERT_EXPORT_PATH}/node2_dbm_certificate.cer ${NODE1_NAME}:/tmp/node2_dbm_certificate.cer
docker cp ${CERT_EXPORT_PATH}/node3_dbm_certificate.cer ${NODE1_NAME}:/tmp/node3_dbm_certificate.cer

# Node2 导入 Node1 和 Node3 的证书（远程）
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no ${CERT_EXPORT_PATH}/node1_dbm_certificate.cer ${SSH_USER}@${NODE2_IP}:${CERT_EXPORT_PATH}/
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no ${CERT_EXPORT_PATH}/node3_dbm_certificate.cer ${SSH_USER}@${NODE2_IP}:${CERT_EXPORT_PATH}/
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "docker cp ${CERT_EXPORT_PATH}/node1_dbm_certificate.cer ${NODE2_NAME}:/tmp/node1_dbm_certificate.cer"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "docker cp ${CERT_EXPORT_PATH}/node3_dbm_certificate.cer ${NODE2_NAME}:/tmp/node3_dbm_certificate.cer"

# Node3 导入 Node1 和 Node2 的证书（远程）
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no ${CERT_EXPORT_PATH}/node1_dbm_certificate.cer ${SSH_USER}@${NODE3_IP}:${CERT_EXPORT_PATH}/
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no ${CERT_EXPORT_PATH}/node2_dbm_certificate.cer ${SSH_USER}@${NODE3_IP}:${CERT_EXPORT_PATH}/
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "docker cp ${CERT_EXPORT_PATH}/node1_dbm_certificate.cer ${NODE3_NAME}:/tmp/node1_dbm_certificate.cer"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "docker cp ${CERT_EXPORT_PATH}/node2_dbm_certificate.cer ${NODE3_NAME}:/tmp/node2_dbm_certificate.cer"

log_info "✅ 证书交换完成"
echo ""

################################################################################
# 步骤3：在所有节点上创建登录账户并导入证书
################################################################################

log_step "步骤 3/8: 创建登录账户并导入证书"

# Node1: 创建登录并导入证书
log_info "在 Node1 上创建登录并导入证书..."
docker exec -i ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "${SA_PASSWORD}" <<EOF
CREATE LOGIN dbm_login WITH PASSWORD = 'LoginPassword123!';
CREATE USER dbm_user FOR LOGIN dbm_login;
GO

CREATE CERTIFICATE dbm_certificate_node2
AUTHORIZATION dbm_user
FROM FILE = '/tmp/node2_dbm_certificate.cer';
GO

CREATE CERTIFICATE dbm_certificate_node3
AUTHORIZATION dbm_user
FROM FILE = '/tmp/node3_dbm_certificate.cer';
GO
EOF
log_info "✅ Node1 登录和证书导入完成"

# Node2: 创建登录并导入证书（远程）
log_info "在 Node2 上创建登录并导入证书..."
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "docker exec -i ${NODE2_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' <<EOF
CREATE LOGIN dbm_login WITH PASSWORD = 'LoginPassword123!';
CREATE USER dbm_user FOR LOGIN dbm_login;
GO

CREATE CERTIFICATE dbm_certificate_node1
AUTHORIZATION dbm_user
FROM FILE = '/tmp/node1_dbm_certificate.cer';
GO

CREATE CERTIFICATE dbm_certificate_node3
AUTHORIZATION dbm_user
FROM FILE = '/tmp/node3_dbm_certificate.cer';
GO
EOF"
log_info "✅ Node2 登录和证书导入完成"

# Node3: 创建登录并导入证书（远程）
log_info "在 Node3 上创建登录并导入证书..."
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "docker exec -i ${NODE3_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' <<EOF
CREATE LOGIN dbm_login WITH PASSWORD = 'LoginPassword123!';
CREATE USER dbm_user FOR LOGIN dbm_login;
GO

CREATE CERTIFICATE dbm_certificate_node1
AUTHORIZATION dbm_user
FROM FILE = '/tmp/node1_dbm_certificate.cer';
GO

CREATE CERTIFICATE dbm_certificate_node2
AUTHORIZATION dbm_user
FROM FILE = '/tmp/node2_dbm_certificate.cer';
GO
EOF"
log_info "✅ Node3 登录和证书导入完成"
echo ""

################################################################################
# 步骤4：在所有节点上创建数据库镜像端点
################################################################################

log_step "步骤 4/8: 在所有节点上创建数据库镜像端点"

# Node1: 创建端点
log_info "在 Node1 上创建端点..."
docker exec -i ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "${SA_PASSWORD}" <<EOF
CREATE ENDPOINT [Hadr_endpoint]
    AS TCP (LISTENER_PORT = ${ENDPOINT_PORT})
    FOR DATA_MIRRORING (
        ROLE = ALL,
        AUTHENTICATION = CERTIFICATE dbm_certificate,
        ENCRYPTION = REQUIRED ALGORITHM AES
    );
GO

ALTER ENDPOINT [Hadr_endpoint] STATE = STARTED;
GO

GRANT CONNECT ON ENDPOINT::[Hadr_endpoint] TO [dbm_login];
GO
EOF
log_info "✅ Node1 端点创建完成"

# Node2: 创建端点（远程）
log_info "在 Node2 上创建端点..."
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "docker exec -i ${NODE2_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' <<EOF
CREATE ENDPOINT [Hadr_endpoint]
    AS TCP (LISTENER_PORT = ${ENDPOINT_PORT})
    FOR DATA_MIRRORING (
        ROLE = ALL,
        AUTHENTICATION = CERTIFICATE dbm_certificate,
        ENCRYPTION = REQUIRED ALGORITHM AES
    );
GO

ALTER ENDPOINT [Hadr_endpoint] STATE = STARTED;
GO

GRANT CONNECT ON ENDPOINT::[Hadr_endpoint] TO [dbm_login];
GO
EOF"
log_info "✅ Node2 端点创建完成"

# Node3: 创建端点（远程）
log_info "在 Node3 上创建端点..."
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "docker exec -i ${NODE3_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' <<EOF
CREATE ENDPOINT [Hadr_endpoint]
    AS TCP (LISTENER_PORT = ${ENDPOINT_PORT})
    FOR DATA_MIRRORING (
        ROLE = ALL,
        AUTHENTICATION = CERTIFICATE dbm_certificate,
        ENCRYPTION = REQUIRED ALGORITHM AES
    );
GO

ALTER ENDPOINT [Hadr_endpoint] STATE = STARTED;
GO

GRANT CONNECT ON ENDPOINT::[Hadr_endpoint] TO [dbm_login];
GO
EOF"
log_info "✅ Node3 端点创建完成"
echo ""

################################################################################
# 步骤5：在主节点上创建测试数据库
################################################################################

log_step "步骤 5/8: 在主节点上创建测试数据库"

log_info "创建数据库: ${DB_NAME}..."
docker exec -i ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "${SA_PASSWORD}" <<EOF
CREATE DATABASE [${DB_NAME}];
GO

USE [${DB_NAME}];
GO

-- 创建测试表
CREATE TABLE TestTable (
    ID INT PRIMARY KEY IDENTITY(1,1),
    Name NVARCHAR(100),
    CreateTime DATETIME DEFAULT GETDATE()
);
GO

-- 插入测试数据
INSERT INTO TestTable (Name) VALUES ('Initial Data on Node1');
INSERT INTO TestTable (Name) VALUES ('Test Record 1');
INSERT INTO TestTable (Name) VALUES ('Test Record 2');
GO

-- 查看测试数据
SELECT * FROM TestTable;
GO
EOF

log_info "✅ 数据库创建完成"
echo ""

################################################################################
# 步骤6：备份数据库（可用性组要求）
################################################################################

log_step "步骤 6/8: 备份测试数据库"

log_info "执行完整备份..."
docker exec -i ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "${SA_PASSWORD}" <<EOF
BACKUP DATABASE [${DB_NAME}] TO DISK = '/var/opt/mssql/data/${DB_NAME}.bak';
GO
EOF

log_info "✅ 数据库备份完成"
echo ""

################################################################################
# 步骤7：创建可用性组
################################################################################

log_step "步骤 7/8: 创建可用性组"

log_info "在主节点上创建可用性组..."
docker exec -i ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "${SA_PASSWORD}" <<EOF
CREATE AVAILABILITY GROUP [${AG_NAME}]
WITH (
    AUTOMATED_BACKUP_PREFERENCE = PRIMARY,
    DB_FAILOVER = OFF,
    DTC_SUPPORT = NONE,
    CLUSTER_TYPE = EXTERNAL
)
FOR DATABASE [${DB_NAME}]
REPLICA ON
    N'node1' WITH (
        ENDPOINT_URL = N'tcp://${NODE1_IP}:${ENDPOINT_PORT}',
        AVAILABILITY_MODE = SYNCHRONOUS_COMMIT,
        FAILOVER_MODE = EXTERNAL,
        SEEDING_MODE = AUTOMATIC
    ),
    N'node2' WITH (
        ENDPOINT_URL = N'tcp://${NODE2_IP}:${ENDPOINT_PORT}',
        AVAILABILITY_MODE = SYNCHRONOUS_COMMIT,
        FAILOVER_MODE = EXTERNAL,
        SEEDING_MODE = AUTOMATIC
    ),
    N'node3' WITH (
        ENDPOINT_URL = N'tcp://${NODE3_IP}:${ENDPOINT_PORT}',
        AVAILABILITY_MODE = SYNCHRONOUS_COMMIT,
        FAILOVER_MODE = EXTERNAL,
        SEEDING_MODE = AUTOMATIC
    );
GO
EOF

log_info "✅ 可用性组创建完成"
echo ""

################################################################################
# 步骤8：从节点加入可用性组
################################################################################

log_step "步骤 8/8: 从节点加入可用性组"

# Node2 加入可用性组（远程）
log_info "Node2 加入可用性组..."
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "docker exec -i ${NODE2_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' <<EOF
ALTER AVAILABILITY GROUP [${AG_NAME}] JOIN WITH (CLUSTER_TYPE = EXTERNAL);
GO

ALTER AVAILABILITY GROUP [${AG_NAME}] GRANT CREATE ANY DATABASE;
GO
EOF"
log_info "✅ Node2 已加入可用性组"

# Node3 加入可用性组（远程）
log_info "Node3 加入可用性组..."
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "docker exec -i ${NODE3_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' <<EOF
ALTER AVAILABILITY GROUP [${AG_NAME}] JOIN WITH (CLUSTER_TYPE = EXTERNAL);
GO

ALTER AVAILABILITY GROUP [${AG_NAME}] GRANT CREATE ANY DATABASE;
GO
EOF"
log_info "✅ Node3 已加入可用性组"
echo ""

################################################################################
# 验证配置
################################################################################

log_step "验证可用性组状态"

log_info "等待数据同步（30秒）..."
sleep 30

log_info "检查可用性组状态..."
docker exec -i ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "${SA_PASSWORD}" <<EOF
-- 查看可用性组状态
SELECT 
    ag.name AS AG_Name,
    ar.replica_server_name AS Server_Name,
    ar.availability_mode_desc AS Availability_Mode,
    ar.failover_mode_desc AS Failover_Mode,
    ars.role_desc AS Current_Role,
    ars.connected_state_desc AS Connection_State,
    ars.synchronization_health_desc AS Sync_Health
FROM sys.availability_groups ag
JOIN sys.availability_replicas ar ON ag.group_id = ar.group_id
LEFT JOIN sys.dm_hadr_availability_replica_states ars ON ar.replica_id = ars.replica_id
ORDER BY ar.replica_server_name;
GO

-- 查看数据库同步状态
SELECT 
    db.name AS Database_Name,
    drs.synchronization_state_desc AS Sync_State,
    drs.synchronization_health_desc AS Sync_Health,
    drs.database_state_desc AS Database_State
FROM sys.dm_hadr_database_replica_states drs
JOIN sys.databases db ON drs.database_id = db.database_id
WHERE db.name = '${DB_NAME}';
GO
EOF

echo ""
echo "=============================================================================="
echo "  配置完成！"
echo "=============================================================================="
echo ""
log_info "✅ 可用性组配置成功完成！"
echo ""
echo "可用性组名称: ${AG_NAME}"
echo "测试数据库: ${DB_NAME}"
echo ""
echo "=============================================================================="
echo "  验证命令"
echo "=============================================================================="
echo ""
echo "# 在主节点查看可用性组状态"
echo "docker exec -it ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' -Q \"SELECT * FROM sys.availability_groups\""
echo ""
echo "# 在从节点2查看数据是否同步"
echo "ssh ${SSH_USER}@${NODE2_IP} \"docker exec -it ${NODE2_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' -Q 'SELECT * FROM ${DB_NAME}.dbo.TestTable'\""
echo ""
echo "# 在从节点3查看数据是否同步"
echo "ssh ${SSH_USER}@${NODE3_IP} \"docker exec -it ${NODE3_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' -Q 'SELECT * FROM ${DB_NAME}.dbo.TestTable'\""
echo ""
echo "# 在主节点插入新数据测试同步"
echo "docker exec -it ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' -Q \"USE ${DB_NAME}; INSERT INTO TestTable (Name) VALUES ('New Test Data'); SELECT * FROM TestTable;\""
echo ""
echo "=============================================================================="
echo "  下一步: 配置 Pacemaker 集群实现自动故障转移"
echo "=============================================================================="
echo "请参考文档第7章配置 Pacemaker 和 Corosync 集群"
echo ""

# 清理临时证书文件
log_info "清理临时证书文件..."
rm -rf ${CERT_EXPORT_PATH}
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "rm -rf ${CERT_EXPORT_PATH}"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "rm -rf ${CERT_EXPORT_PATH}"

log_info "✅ 全部完成！"
