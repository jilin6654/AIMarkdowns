#!/bin/bash
################################################################################
# SQL Server 高可用集群 - 全节点自动部署脚本
# 用途: 在主节点执行，通过SSH自动部署所有节点的SQL Server容器
# 作者: AI助手
# 版本: 2.0
# 日期: 2024
# 说明: 
#   1. 此脚本只需在主节点(Node1)上执行
#   2. 通过SSH自动连接并部署从节点(Node2/Node3)
#   3. 使用宿主机网络模式(--network host)，无需端口映射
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
echo "  SQL Server 高可用集群 - 全节点自动部署脚本"
echo "=============================================================================="
echo ""

log_warn "重要提示："
log_warn "1. 此脚本必须在主节点(Node1)上执行"
log_warn "2. 请确保主节点可以SSH连接到其他两个节点（建议配置免密登录）"
log_warn "3. 所有节点必须已安装Docker"
log_warn "4. 使用宿主机网络模式，请确保各节点防火墙允许1433和5022端口"
echo ""

read -p "是否继续? (y/n): " CONTINUE
if [ "$CONTINUE" != "y" ] && [ "$CONTINUE" != "Y" ]; then
    log_error "操作已取消"
    exit 1
fi

echo ""
log_info "开始配置向导，请输入以下信息："
echo ""

# 1. 输入节点IP（必填）
log_info "配置IP地址 (示例: 192.168.1.101)"
while true; do
    read -p "请输入主节点(Node1)的IP地址 (必填): " NODE1_IP
    
    if [ -z "$NODE1_IP" ]; then
        log_error "IP地址不能为空，请输入"
        continue
    fi
    
    if [[ $NODE1_IP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
        log_info "主节点IP: ${NODE1_IP}"
        break
    else
        log_error "无效的IP地址格式，请重新输入"
    fi
done

while true; do
    read -p "请输入从节点2的IP地址 (必填, 示例: 192.168.1.102): " NODE2_IP
    if [ -z "$NODE2_IP" ]; then
        log_error "IP地址不能为空，请输入"
        continue
    fi
    if [[ $NODE2_IP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
        break
    else
        log_error "无效的IP地址格式，请重新输入"
    fi
done

while true; do
    read -p "请输入从节点3的IP地址 (必填, 示例: 192.168.1.103): " NODE3_IP
    if [ -z "$NODE3_IP" ]; then
        log_error "IP地址不能为空，请输入"
        continue
    fi
    if [[ $NODE3_IP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
        break
    else
        log_error "无效的IP地址格式，请重新输入"
    fi
done

while true; do
    read -p "请输入虚拟IP(VIP)地址 (必填, 示例: 192.168.1.100): " VIP
    if [ -z "$VIP" ]; then
        log_error "IP地址不能为空，请输入"
        continue
    fi
    if [[ $VIP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
        break
    else
        log_error "无效的IP地址格式，请重新输入"
    fi
done

# 2. 输入SSH用户名和密码
echo ""
log_info "配置SSH连接信息（用于连接从节点）"
read -p "请输入SSH用户名 [默认: root]: " SSH_USER
SSH_USER=${SSH_USER:-root}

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
    read -sp "请输入SA密码 (至少8位，包含大小写字母、数字和特殊字符): " SA_PASSWORD
    echo ""
    
    if [ ${#SA_PASSWORD} -lt 8 ]; then
        log_error "密码长度至少8位"
        continue
    fi
    
    if ! [[ $SA_PASSWORD =~ [A-Z] ]] || ! [[ $SA_PASSWORD =~ [a-z] ]] || ! [[ $SA_PASSWORD =~ [0-9] ]] || ! [[ $SA_PASSWORD =~ [^a-zA-Z0-9] ]]; then
        log_error "密码必须包含大小写字母、数字和特殊字符"
        continue
    fi
    
    read -sp "请再次输入SA密码以确认: " SA_PASSWORD_CONFIRM
    echo ""
    
    if [ "$SA_PASSWORD" = "$SA_PASSWORD_CONFIRM" ]; then
        log_info "密码设置成功"
        break
    else
        log_error "两次密码不一致，请重新输入"
    fi
done

# 4. 输入资源限制
echo ""
log_info "配置资源限制"
read -p "请输入Docker容器内存限制(GB) [默认: 8]: " INPUT_MEMORY
MEMORY_GB=${INPUT_MEMORY:-8}
MEMORY_LIMIT="${MEMORY_GB}g"
MEMORY_SWAP="${MEMORY_GB}g"

read -p "请输入Docker容器CPU核心数 [默认: 8]: " INPUT_CPU
CPU_LIMIT=${INPUT_CPU:-8}

read -p "请输入SQL Server最大内存(MB) [默认: 3072, 建议为容器内存的1/3-1/2]: " INPUT_SQL_MEMORY
SQL_MAX_MEMORY=${INPUT_SQL_MEMORY:-3072}

################################################################################
# 固定配置
################################################################################

# 节点信息
NODE1_NAME="sqlserver-node1"
NODE2_NAME="sqlserver-node2"
NODE3_NAME="sqlserver-node3"

# SQL Server配置
SQL_IMAGE="mcr.microsoft.com/mssql/server:2017-latest"

################################################################################
# 配置确认
################################################################################

echo ""
echo "=============================================================================="
echo "  配置确认"
echo "=============================================================================="
echo "主节点(Node1) IP: ${NODE1_IP}"
echo "从节点2 IP: ${NODE2_IP}"
echo "从节点3 IP: ${NODE3_IP}"
echo "虚拟IP(VIP): ${VIP}"
echo "SSH用户: ${SSH_USER}"
echo "SA密码: ********"
echo "容器内存限制: ${MEMORY_LIMIT}"
echo "容器CPU限制: ${CPU_LIMIT} 核"
echo "SQL Server最大内存: ${SQL_MAX_MEMORY} MB"
echo "网络模式: host (宿主机网络)"
echo "=============================================================================="
echo ""

read -p "配置正确吗? (y/n): " CONFIRM
if [ "$CONFIRM" != "y" ] && [ "$CONFIRM" != "Y" ]; then
    log_error "部署已取消"
    exit 1
fi

################################################################################
# 检查并安装sshpass工具
################################################################################

echo ""
log_step "检查sshpass工具"

if ! command -v sshpass &> /dev/null; then
    log_warn "sshpass未安装，正在自动安装..."
    
    if [ -f /etc/debian_version ]; then
        sudo apt-get update && sudo apt-get install -y sshpass
    elif [ -f /etc/redhat-release ]; then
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

################################################################################
# 部署函数定义
################################################################################

# 部署单个节点的函数
deploy_node() {
    local NODE_NUM=$1
    local NODE_IP=$2
    local NODE_NAME=$3
    local HOST_NAME=$4
    local IS_LOCAL=$5
    
    echo ""
    echo "=============================================================================="
    echo "  部署节点: ${NODE_NAME} (${NODE_IP})"
    echo "=============================================================================="
    echo ""
    
    # 构建部署命令
    local DEPLOY_CMD=$(cat <<'DEPLOY_SCRIPT_END'
set -e

# 配置主机名
sudo hostnamectl set-hostname __HOSTNAME__

# 配置hosts文件（先删除旧配置，避免重复）
sudo sed -i '/# SQL Server HA Cluster/,+4d' /etc/hosts
cat << EOF | sudo tee -a /etc/hosts
# SQL Server HA Cluster
__VIP__   sqlserver-vip
__NODE1_IP__   node1
__NODE2_IP__   node2
__NODE3_IP__   node3
EOF

# 拉取SQL Server镜像
docker pull __SQL_IMAGE__

# 停止并删除旧容器
docker stop __NODE_NAME__ 2>/dev/null || true
docker rm __NODE_NAME__ 2>/dev/null || true

# 启动SQL Server容器（使用host网络）
docker run -d \
  --name __NODE_NAME__ \
  --hostname __HOSTNAME__ \
  --network host \
  -e "ACCEPT_EULA=Y" \
  -e "SA_PASSWORD=__SA_PASSWORD__" \
  -e "MSSQL_AGENT_ENABLED=true" \
  -e "MSSQL_PID=Enterprise" \
  --cpus="__CPU_LIMIT__" \
  --memory="__MEMORY_LIMIT__" \
  --memory-swap="__MEMORY_SWAP__" \
  --restart=always \
  __SQL_IMAGE__

# 等待SQL Server启动
echo "等待SQL Server初始化（约60秒）..."
sleep 60

# 配置SQL Server内存限制
docker exec -i __NODE_NAME__ /opt/mssql-tools/bin/sqlcmd \
  -S localhost -U SA -P "__SA_PASSWORD__" \
  -Q "EXEC sp_configure 'show advanced options', 1; RECONFIGURE; EXEC sp_configure 'max server memory', __SQL_MAX_MEMORY__; RECONFIGURE;"

# 启用Always On
docker exec -i __NODE_NAME__ /bin/bash -c "/opt/mssql/bin/mssql-conf set hadr.hadrenabled 1"

# 重启容器
docker restart __NODE_NAME__

# 等待重启完成
echo "等待SQL Server重启（约30秒）..."
sleep 30

# 验证Always On状态
RETRY_COUNT=0
while [ $RETRY_COUNT -lt 3 ]; do
    HADR_STATUS=$(docker exec -i __NODE_NAME__ /opt/mssql-tools/bin/sqlcmd \
      -S localhost -U SA -P "__SA_PASSWORD__" \
      -Q "SET NOCOUNT ON; SELECT SERVERPROPERTY('IsHadrEnabled')" -h -1 2>/dev/null | tr -d '[:space:]' || echo "0")
    
    if [ "$HADR_STATUS" = "1" ]; then
        echo "✅ Always On已成功启用"
        break
    else
        RETRY_COUNT=$((RETRY_COUNT + 1))
        if [ $RETRY_COUNT -lt 3 ]; then
            echo "验证失败，等待10秒后重试... ($RETRY_COUNT/3)"
            sleep 10
        else
            echo "❌ Always On启用失败，请检查容器日志"
        fi
    fi
done

echo "✅ 节点 __NODE_NAME__ 部署完成"
DEPLOY_SCRIPT_END
)
    
    # 替换占位符
    DEPLOY_CMD="${DEPLOY_CMD//__HOSTNAME__/${HOST_NAME}}"
    DEPLOY_CMD="${DEPLOY_CMD//__VIP__/${VIP}}"
    DEPLOY_CMD="${DEPLOY_CMD//__NODE1_IP__/${NODE1_IP}}"
    DEPLOY_CMD="${DEPLOY_CMD//__NODE2_IP__/${NODE2_IP}}"
    DEPLOY_CMD="${DEPLOY_CMD//__NODE3_IP__/${NODE3_IP}}"
    DEPLOY_CMD="${DEPLOY_CMD//__SQL_IMAGE__/${SQL_IMAGE}}"
    DEPLOY_CMD="${DEPLOY_CMD//__NODE_NAME__/${NODE_NAME}}"
    DEPLOY_CMD="${DEPLOY_CMD//__SA_PASSWORD__/${SA_PASSWORD}}"
    DEPLOY_CMD="${DEPLOY_CMD//__CPU_LIMIT__/${CPU_LIMIT}}"
    DEPLOY_CMD="${DEPLOY_CMD//__MEMORY_LIMIT__/${MEMORY_LIMIT}}"
    DEPLOY_CMD="${DEPLOY_CMD//__MEMORY_SWAP__/${MEMORY_SWAP}}"
    DEPLOY_CMD="${DEPLOY_CMD//__SQL_MAX_MEMORY__/${SQL_MAX_MEMORY}}"
    
    # 执行部署
    if [ "$IS_LOCAL" = "true" ]; then
        log_info "在本地执行部署..."
        eval "$DEPLOY_CMD"
    else
        log_info "通过SSH在远程节点执行部署..."
        sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE_IP} "bash -s" <<< "$DEPLOY_CMD"
    fi
    
    log_info "✅ 节点 ${NODE_NAME} 部署完成"
}

################################################################################
# 主程序 - 部署所有节点
################################################################################

echo ""
echo "=============================================================================="
echo "  开始部署所有节点"
echo "=============================================================================="
echo ""

# 1. 检查本地Docker环境
log_step "检查本地Docker环境"
if ! command -v docker &> /dev/null; then
    log_error "Docker未安装，请先安装Docker"
    exit 1
fi
log_info "Docker版本: $(docker --version)"
echo ""

# 2. 部署主节点 (Node1) - 本地执行
log_step "1/3 部署主节点 (Node1)"
deploy_node 1 "${NODE1_IP}" "${NODE1_NAME}" "node1" "true"

# 3. 部署从节点2 - 远程SSH执行
log_step "2/3 部署从节点 (Node2)"
deploy_node 2 "${NODE2_IP}" "${NODE2_NAME}" "node2" "false"

# 4. 部署从节点3 - 远程SSH执行
log_step "3/3 部署从节点 (Node3)"
deploy_node 3 "${NODE3_IP}" "${NODE3_NAME}" "node3" "false"

################################################################################
# 显示部署结果
################################################################################

echo ""
echo "=============================================================================="
echo "  所有节点部署完成 - 容器信息"
echo "=============================================================================="
echo ""

log_info "Node1 容器状态:"
docker ps --filter "name=${NODE1_NAME}" --format "table {{.Names}}\t{{.Status}}\t{{.Networks}}"
echo ""

log_info "Node2 容器状态:"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} \
    "docker ps --filter 'name=${NODE2_NAME}' --format 'table {{.Names}}\t{{.Status}}\t{{.Networks}}'"
echo ""

log_info "Node3 容器状态:"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} \
    "docker ps --filter 'name=${NODE3_NAME}' --format 'table {{.Names}}\t{{.Status}}\t{{.Networks}}'"
echo ""

################################################################################
# 网络连通性测试
################################################################################

echo "=============================================================================="
echo "  网络连通性测试"
echo "=============================================================================="

log_info "测试各节点之间的SQL Server连接..."

# 测试从Node1到Node2
log_info "测试 Node1 -> Node2 (1433端口)..."
if timeout 5 bash -c "</dev/tcp/${NODE2_IP}/1433" 2>/dev/null; then
    log_info "✅ Node1 可以连接到 Node2:1433"
else
    log_warn "❌ Node1 无法连接到 Node2:1433"
fi

# 测试从Node1到Node3
log_info "测试 Node1 -> Node3 (1433端口)..."
if timeout 5 bash -c "</dev/tcp/${NODE3_IP}/1433" 2>/dev/null; then
    log_info "✅ Node1 可以连接到 Node3:1433"
else
    log_warn "❌ Node1 无法连接到 Node3:1433"
fi

# 测试5022端口（HADR端口）
log_info "测试 Node1 -> Node2 (5022端口)..."
if timeout 5 bash -c "</dev/tcp/${NODE2_IP}/5022" 2>/dev/null; then
    log_info "✅ Node1 可以连接到 Node2:5022"
else
    log_warn "❌ Node1 无法连接到 Node2:5022"
fi

log_info "测试 Node1 -> Node3 (5022端口)..."
if timeout 5 bash -c "</dev/tcp/${NODE3_IP}/5022" 2>/dev/null; then
    log_info "✅ Node1 可以连接到 Node3:5022"
else
    log_warn "❌ Node1 无法连接到 Node3:5022"
fi

echo ""

################################################################################
# 连接信息
################################################################################

echo "=============================================================================="
echo "  连接信息"
echo "=============================================================================="
echo ""
echo "节点1 (主节点):"
echo "  容器名称: ${NODE1_NAME}"
echo "  主机名: node1"
echo "  IP地址: ${NODE1_IP}"
echo "  连接字符串: Server=${NODE1_IP},1433;User Id=SA;Password=${SA_PASSWORD};TrustServerCertificate=True;"
echo ""
echo "节点2 (从节点):"
echo "  容器名称: ${NODE2_NAME}"
echo "  主机名: node2"
echo "  IP地址: ${NODE2_IP}"
echo "  连接字符串: Server=${NODE2_IP},1433;User Id=SA;Password=${SA_PASSWORD};TrustServerCertificate=True;"
echo ""
echo "节点3 (从节点):"
echo "  容器名称: ${NODE3_NAME}"
echo "  主机名: node3"
echo "  IP地址: ${NODE3_IP}"
echo "  连接字符串: Server=${NODE3_IP},1433;User Id=SA;Password=${SA_PASSWORD};TrustServerCertificate=True;"
echo ""
echo "虚拟IP: ${VIP}"
echo ""

################################################################################
# 下一步操作提示
################################################################################

echo "=============================================================================="
echo "  下一步操作"
echo "=============================================================================="
echo "1. 运行 setup-availability-group-distributed.sh 配置可用性组"
echo "2. 配置Pacemaker集群实现自动故障转移（参考文档第7章）"
echo ""

################################################################################
# 验证命令
################################################################################

echo "=============================================================================="
echo "  验证命令"
echo "=============================================================================="
echo ""
echo "# 查看Node1容器日志"
echo "docker logs ${NODE1_NAME}"
echo ""
echo "# 查看Node2容器日志"
echo "ssh ${SSH_USER}@${NODE2_IP} 'docker logs ${NODE2_NAME}'"
echo ""
echo "# 查看Node3容器日志"
echo "ssh ${SSH_USER}@${NODE3_IP} 'docker logs ${NODE3_NAME}'"
echo ""
echo "# 连接Node1的SQL Server"
echo "docker exec -it ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}'"
echo ""
echo "# 检查Node1的Always On状态"
echo "docker exec -it ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' -Q \"SELECT SERVERPROPERTY('IsHadrEnabled') AS IsAlwaysOnEnabled\""
echo ""
echo "# 检查Node2的Always On状态"
echo "ssh ${SSH_USER}@${NODE2_IP} \"docker exec -it ${NODE2_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' -Q \\\"SELECT SERVERPROPERTY('IsHadrEnabled') AS IsAlwaysOnEnabled\\\"\""
echo ""
echo "# 检查Node3的Always On状态"
echo "ssh ${SSH_USER}@${NODE3_IP} \"docker exec -it ${NODE3_NAME} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '${SA_PASSWORD}' -Q \\\"SELECT SERVERPROPERTY('IsHadrEnabled') AS IsAlwaysOnEnabled\\\"\""
echo ""

log_info "✅ 所有节点部署完成！"
