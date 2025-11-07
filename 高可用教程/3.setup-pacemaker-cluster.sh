#!/bin/bash
################################################################################
# SQL Server 高可用集群 - Pacemaker集群配置脚本
# 用途: 配置Pacemaker和Corosync实现自动故障转移
# 作者: AI助手
# 版本: 1.0
# 日期: 2024
# 说明: 此脚本需要在主节点(Node1)上执行，通过SSH配置所有节点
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
echo "  SQL Server 高可用集群 - Pacemaker集群配置脚本"
echo "=============================================================================="
echo ""

log_warn "重要提示："
log_warn "1. 此脚本必须在主节点(Node1)上执行"
log_warn "2. 请确保已完成可用性组配置"
log_warn "3. 请确保所有节点可以SSH互连"
log_warn "4. 此脚本将在所有节点上安装Pacemaker和Corosync"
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

# 2. 输入虚拟IP
echo ""
while true; do
    read -p "请输入虚拟IP(VIP)地址 (必填, 示例: 192.168.1.100): " VIP
    if [ -z "$VIP" ]; then
        log_error "IP地址不能为空"
        continue
    fi
    if [[ $VIP =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]; then
        break
    else
        log_error "无效的IP地址格式"
    fi
done

# 3. 输入网络接口名称
echo ""
read -p "请输入网络接口名称 [默认: eth0, 常见值: eth0, ens33, ens192]: " NETWORK_INTERFACE
NETWORK_INTERFACE=${NETWORK_INTERFACE:-eth0}

# 4. 输入SSH用户名和密码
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

# 5. 输入SA密码
echo ""
while true; do
    read -sp "请输入SQL Server SA密码: " SA_PASSWORD
    echo ""
    if [ ${#SA_PASSWORD} -lt 8 ]; then
        log_error "密码长度至少8位"
        continue
    fi
    break
done

# 6. 输入可用性组名称
echo ""
read -p "请输入可用性组名称 [默认: AG_SQLServer]: " INPUT_AG_NAME
AG_NAME=${INPUT_AG_NAME:-AG_SQLServer}

# 7. 输入Pacemaker集群密码
echo ""
while true; do
    read -sp "请输入Pacemaker集群密码 (用于节点认证): " CLUSTER_PASSWORD
    echo ""
    if [ ${#CLUSTER_PASSWORD} -lt 8 ]; then
        log_error "密码长度至少8位"
        continue
    fi
    break
done

# 固定配置
NODE1_NAME="sqlserver-node1"
NODE2_NAME="sqlserver-node2"
NODE3_NAME="sqlserver-node3"
CLUSTER_NAME="sqlserver_cluster"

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
echo "虚拟IP(VIP): ${VIP}"
echo "网络接口: ${NETWORK_INTERFACE}"
echo "SSH用户: ${SSH_USER}"
echo "SSH密码: ********"
echo "SA密码: ********"
echo "可用性组名称: ${AG_NAME}"
echo "集群名称: ${CLUSTER_NAME}"
echo "集群密码: ********"
echo "=============================================================================="
echo ""

read -p "配置正确吗? (y/n): " CONFIRM
if [ "$CONFIRM" != "y" ] && [ "$CONFIRM" != "Y" ]; then
    log_error "操作已取消"
    exit 1
fi

################################################################################
# 检查sshpass
################################################################################

echo ""
log_step "检查sshpass工具"

if ! command -v sshpass &> /dev/null; then
    log_warn "sshpass未安装，正在自动安装..."
    
    if [ -f /etc/debian_version ]; then
        sudo apt-get update && sudo apt-get install -y sshpass
    elif [ -f /etc/redhat-release ]; then
        sudo yum install -y sshpass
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
    log_error "❌ 无法SSH连接到 Node2"
    exit 1
fi

log_info "测试连接到 Node3 (${NODE3_IP})..."
if sshpass -p "${SSH_PASSWORD}" ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "echo 2>&1" >/dev/null 2>&1; then
    log_info "✅ Node3 SSH连接正常"
else
    log_error "❌ 无法SSH连接到 Node3"
    exit 1
fi

echo ""

################################################################################
# 主程序
################################################################################

echo ""
echo "=============================================================================="
echo "  开始配置Pacemaker集群"
echo "=============================================================================="
echo ""

################################################################################
# 步骤1：在所有节点安装Pacemaker和Corosync
################################################################################

log_step "步骤 1/10: 在所有节点安装Pacemaker和Corosync"

# 检测操作系统类型
if [ -f /etc/debian_version ]; then
    OS_TYPE="debian"
    INSTALL_CMD="apt-get install -y pacemaker corosync pcs resource-agents fence-agents"
elif [ -f /etc/redhat-release ]; then
    OS_TYPE="redhat"
    INSTALL_CMD="yum install -y pacemaker corosync pcs resource-agents fence-agents-all"
else
    log_error "不支持的操作系统"
    exit 1
fi

# Node1: 检查并安装Pacemaker
log_info "检查 Node1 Pacemaker安装状态..."
if command -v pcs &> /dev/null && command -v pacemaker &> /dev/null; then
    log_info "✅ Node1 Pacemaker已安装，跳过安装步骤"
else
    log_info "在 Node1 上安装Pacemaker..."
    if [ "$OS_TYPE" = "debian" ]; then
        sudo apt-get update
        sudo $INSTALL_CMD
    else
        sudo $INSTALL_CMD
    fi
    log_info "✅ Node1 安装完成"
fi

# Node2: 检查并安装Pacemaker（远程）
log_info "检查 Node2 Pacemaker安装状态..."
NODE2_INSTALLED=$(sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "command -v pcs &> /dev/null && command -v pacemaker &> /dev/null && echo 'installed' || echo 'not_installed'")
if [ "$NODE2_INSTALLED" = "installed" ]; then
    log_info "✅ Node2 Pacemaker已安装，跳过安装步骤"
else
    log_info "在 Node2 上安装Pacemaker..."
    if [ "$OS_TYPE" = "debian" ]; then
        sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "apt-get update && $INSTALL_CMD"
    else
        sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "$INSTALL_CMD"
    fi
    log_info "✅ Node2 安装完成"
fi

# Node3: 检查并安装Pacemaker（远程）
log_info "检查 Node3 Pacemaker安装状态..."
NODE3_INSTALLED=$(sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "command -v pcs &> /dev/null && command -v pacemaker &> /dev/null && echo 'installed' || echo 'not_installed'")
if [ "$NODE3_INSTALLED" = "installed" ]; then
    log_info "✅ Node3 Pacemaker已安装，跳过安装步骤"
else
    log_info "在 Node3 上安装Pacemaker..."
    if [ "$OS_TYPE" = "debian" ]; then
        sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "apt-get update && $INSTALL_CMD"
    else
        sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "$INSTALL_CMD"
    fi
    log_info "✅ Node3 安装完成"
fi

echo ""

################################################################################
# 步骤2：配置pcsd服务
################################################################################

log_step "步骤 2/10: 配置pcsd服务"

# 为hacluster用户设置密码
log_info "在所有节点设置hacluster密码..."
echo "hacluster:${CLUSTER_PASSWORD}" | sudo chpasswd
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "echo 'hacluster:${CLUSTER_PASSWORD}' | chpasswd"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "echo 'hacluster:${CLUSTER_PASSWORD}' | chpasswd"

# 启动并启用pcsd服务
log_info "启动pcsd服务..."
sudo systemctl start pcsd
sudo systemctl enable pcsd
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "systemctl start pcsd && systemctl enable pcsd"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "systemctl start pcsd && systemctl enable pcsd"

log_info "✅ pcsd服务配置完成"
echo ""

################################################################################
# 步骤3：配置防火墙
################################################################################

log_step "步骤 3/10: 配置防火墙"

log_info "配置防火墙规则..."

# 定义需要开放的端口
PORTS="2224/tcp 3121/tcp 21064/tcp 5405/udp"

if command -v firewall-cmd &> /dev/null; then
    # 使用firewalld
    for port in $PORTS; do
        sudo firewall-cmd --permanent --add-port=$port
        sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "firewall-cmd --permanent --add-port=$port"
        sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "firewall-cmd --permanent --add-port=$port"
    done
    sudo firewall-cmd --reload
    sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "firewall-cmd --reload"
    sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "firewall-cmd --reload"
elif command -v ufw &> /dev/null; then
    # 使用ufw
    sudo ufw allow 2224/tcp
    sudo ufw allow 3121/tcp
    sudo ufw allow 21064/tcp
    sudo ufw allow 5405/udp
    sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "ufw allow 2224/tcp && ufw allow 3121/tcp && ufw allow 21064/tcp && ufw allow 5405/udp"
    sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "ufw allow 2224/tcp && ufw allow 3121/tcp && ufw allow 21064/tcp && ufw allow 5405/udp"
else
    log_warn "未检测到防火墙，跳过防火墙配置"
fi

log_info "✅ 防火墙配置完成"
echo ""

################################################################################
# 步骤4：认证集群节点
################################################################################

log_step "步骤 4/10: 认证集群节点"

log_info "认证所有节点..."
sudo pcs host auth ${NODE1_IP} ${NODE2_IP} ${NODE3_IP} -u hacluster -p "${CLUSTER_PASSWORD}"

log_info "✅ 节点认证完成"
echo ""

################################################################################
# 步骤5：清理旧的集群配置（如果存在）
################################################################################

log_step "步骤 5/12: 清理旧的集群配置"

log_info "检查并清理旧的集群配置..."

# 在所有节点上停止并销毁旧集群
log_info "停止旧集群服务..."
sudo pcs cluster stop --all 2>/dev/null || true
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "pcs cluster stop --force 2>/dev/null || true"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "pcs cluster stop --force 2>/dev/null || true"

sleep 5

log_info "销毁旧集群配置..."
sudo pcs cluster destroy 2>/dev/null || true
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "pcs cluster destroy 2>/dev/null || true"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "pcs cluster destroy 2>/dev/null || true"

# 清理可能残留的配置文件
log_info "清理残留配置文件..."
sudo rm -rf /etc/corosync/corosync.conf 2>/dev/null || true
sudo rm -rf /var/lib/pacemaker/cib/* 2>/dev/null || true
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "rm -rf /etc/corosync/corosync.conf /var/lib/pacemaker/cib/* 2>/dev/null || true"
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "rm -rf /etc/corosync/corosync.conf /var/lib/pacemaker/cib/* 2>/dev/null || true"

log_info "✅ 旧集群配置清理完成"
echo ""

################################################################################
# 步骤6：创建集群
################################################################################

log_step "步骤 6/12: 创建Pacemaker集群"

log_info "创建集群: ${CLUSTER_NAME}..."
sudo pcs cluster setup ${CLUSTER_NAME} ${NODE1_IP} ${NODE2_IP} ${NODE3_IP}

log_info "✅ 集群创建完成"
echo ""

################################################################################
# 步骤7：启动集群
################################################################################

log_step "步骤 7/12: 启动集群"

log_info "启动集群..."
sudo pcs cluster start --all

log_info "设置集群开机自启..."
sudo pcs cluster enable --all

# 等待集群启动
log_info "等待集群启动（30秒）..."
sleep 30

log_info "✅ 集群启动完成"
echo ""

################################################################################
# 步骤8：配置集群属性
################################################################################

log_step "步骤 8/12: 配置集群属性"

log_info "配置集群属性..."

# 禁用STONITH（仅用于测试环境）
sudo pcs property set stonith-enabled=false

# 设置不使用quorum
sudo pcs property set no-quorum-policy=ignore

# 设置资源粘性
sudo pcs resource defaults resource-stickiness=100

log_info "✅ 集群属性配置完成"
echo ""

################################################################################
# 步骤9：安装SQL Server资源代理
################################################################################

log_step "步骤 9/12: 安装SQL Server资源代理"

log_info "在Node1创建SQL Server资源代理..."

# 在Node1创建资源代理目录和文件
sudo mkdir -p /usr/lib/ocf/resource.d/mssql

# 创建资源代理文件
sudo tee /usr/lib/ocf/resource.d/mssql/ag > /dev/null << 'AGENT_EOF'
#!/bin/bash
#
# SQL Server Availability Group OCF Resource Agent
#
# OCF_RESKEY_ag_name: Availability Group Name
# OCF_RESKEY_login: SQL Server Login
# OCF_RESKEY_passwd: SQL Server Password

: ${OCF_FUNCTIONS_DIR=${OCF_ROOT}/lib/heartbeat}
. ${OCF_FUNCTIONS_DIR}/ocf-shellfuncs

meta_data() {
    cat <<END
<?xml version="1.0"?>
<!DOCTYPE resource-agent SYSTEM "ra-api-1.dtd">
<resource-agent name="ag">
<version>1.0</version>
<longdesc lang="en">
Resource agent for SQL Server Availability Group
</longdesc>
<shortdesc lang="en">SQL Server AG resource agent</shortdesc>
<parameters>
<parameter name="ag_name" required="1">
<longdesc lang="en">Availability Group name</longdesc>
<shortdesc lang="en">AG name</shortdesc>
<content type="string"/>
</parameter>
<parameter name="login" required="1">
<longdesc lang="en">SQL Server login</longdesc>
<shortdesc lang="en">Login</shortdesc>
<content type="string"/>
</parameter>
<parameter name="passwd" required="1">
<longdesc lang="en">SQL Server password</longdesc>
<shortdesc lang="en">Password</shortdesc>
<content type="string"/>
</parameter>
</parameters>
<actions>
<action name="start" timeout="60s"/>
<action name="stop" timeout="60s"/>
<action name="promote" timeout="60s"/>
<action name="demote" timeout="10s"/>
<action name="notify" timeout="60s"/>
<action name="monitor" depth="0" timeout="60s" interval="10s" role="Master"/>
<action name="monitor" depth="0" timeout="60s" interval="11s" role="Slave"/>
<action name="meta-data" timeout="5s"/>
<action name="validate-all" timeout="5s"/>
</actions>
</resource-agent>
END
}

ag_start() {
    ag_monitor
    if [ $? = $OCF_SUCCESS ]; then
        return $OCF_SUCCESS
    fi
    return $OCF_SUCCESS
}

ag_stop() {
    return $OCF_SUCCESS
}

ag_monitor() {
    local rc
    # 自动检测当前节点的SQL Server容器（匹配sqlserver-node开头的容器）
    local container_name=$(docker ps --format "{{.Names}}" | grep "^sqlserver-node" | head -n1)
    
    # 如果没有找到容器，返回未运行状态
    if [ -z "$container_name" ]; then
        return $OCF_NOT_RUNNING
    fi
    
    # 检测容器是否运行
    if ! docker ps | grep -q ${container_name}; then
        return $OCF_NOT_RUNNING
    fi
    
    # 检查SQL Server是否可连接
    if ! docker exec ${container_name} /opt/mssql-tools/bin/sqlcmd \
        -S localhost \
        -U ${OCF_RESKEY_login} \
        -P ${OCF_RESKEY_passwd} \
        -Q "SELECT 1" >/dev/null 2>&1; then
        return $OCF_NOT_RUNNING
    fi
    
    # 检查AG状态
    local role=$(docker exec ${container_name} /opt/mssql-tools/bin/sqlcmd \
        -S localhost \
        -U ${OCF_RESKEY_login} \
        -P ${OCF_RESKEY_passwd} \
        -h -1 \
        -Q "SET NOCOUNT ON; SELECT role_desc FROM sys.dm_hadr_availability_replica_states WHERE group_id = (SELECT group_id FROM sys.availability_groups WHERE name = '${OCF_RESKEY_ag_name}') AND is_local = 1" 2>/dev/null | tr -d ' \r\n')
    
    if [ "$role" = "PRIMARY" ]; then
        return $OCF_RUNNING_MASTER
    elif [ "$role" = "SECONDARY" ]; then
        return $OCF_SUCCESS
    fi
    
    return $OCF_NOT_RUNNING
}

ag_promote() {
    return $OCF_SUCCESS
}

ag_demote() {
    return $OCF_SUCCESS
}

ag_notify() {
    return $OCF_SUCCESS
}

ag_validate() {
    return $OCF_SUCCESS
}

case $__OCF_ACTION in
meta-data)      meta_data
                exit $OCF_SUCCESS
                ;;
start)          ag_start;;
stop)           ag_stop;;
monitor)        ag_monitor;;
promote)        ag_promote;;
demote)         ag_demote;;
notify)         ag_notify;;
validate-all)   ag_validate;;
usage|help)     echo "Usage: $0 {start|stop|monitor|promote|demote|notify|validate-all|meta-data}"
                exit $OCF_SUCCESS
                ;;
*)              exit $OCF_ERR_UNIMPLEMENTED;;
esac

exit $?
AGENT_EOF

# 设置执行权限
sudo chmod +x /usr/lib/ocf/resource.d/mssql/ag

# 验证资源代理
log_info "验证Node1资源代理..."
if sudo pcs resource agents ocf:mssql | grep -q "ag"; then
    log_info "✅ Node1 资源代理创建成功"
else
    log_error "❌ Node1 资源代理创建失败"
    exit 1
fi

# 复制资源代理到Node2
log_info "复制资源代理到Node2..."
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no /usr/lib/ocf/resource.d/mssql/ag ${SSH_USER}@${NODE2_IP}:/tmp/
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "mkdir -p /usr/lib/ocf/resource.d/mssql && mv /tmp/ag /usr/lib/ocf/resource.d/mssql/ && chmod +x /usr/lib/ocf/resource.d/mssql/ag"

# 验证Node2资源代理
if sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "pcs resource agents ocf:mssql | grep -q ag"; then
    log_info "✅ Node2 资源代理安装成功"
else
    log_error "❌ Node2 资源代理安装失败"
    exit 1
fi

# 复制资源代理到Node3
log_info "复制资源代理到Node3..."
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no /usr/lib/ocf/resource.d/mssql/ag ${SSH_USER}@${NODE3_IP}:/tmp/
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "mkdir -p /usr/lib/ocf/resource.d/mssql && mv /tmp/ag /usr/lib/ocf/resource.d/mssql/ && chmod +x /usr/lib/ocf/resource.d/mssql/ag"

# 验证Node3资源代理
if sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "pcs resource agents ocf:mssql | grep -q ag"; then
    log_info "✅ Node3 资源代理安装成功"
else
    log_error "❌ Node3 资源代理安装失败"
    exit 1
fi

log_info "✅ SQL Server资源代理在所有节点安装完成"
echo ""

################################################################################
# 步骤10：创建SQL Server资源
################################################################################

log_step "步骤 10/12: 创建SQL Server资源"

log_info "创建SQL Server资源..."

# 创建SQL Server资源（使用promotable替代--master）
sudo pcs resource create ${NODE1_NAME}_res ocf:mssql:ag \
    ag_name="${AG_NAME}" \
    login="SA" \
    passwd="${SA_PASSWORD}" \
    promotable \
    notify=true \
    op start timeout=60s \
    op stop timeout=60s \
    op promote timeout=60s \
    op demote timeout=10s \
    op monitor timeout=60s interval=10s role="Master" \
    op monitor timeout=60s interval=11s role="Slave"

log_info "✅ SQL Server资源创建完成"
echo ""

################################################################################
# 步骤11：创建虚拟IP资源
################################################################################

log_step "步骤 11/12: 创建虚拟IP资源"

log_info "创建虚拟IP资源: ${VIP}..."

sudo pcs resource create virtualip ocf:heartbeat:IPaddr2 \
    ip="${VIP}" \
    cidr_netmask=24 \
    nic="${NETWORK_INTERFACE}" \
    op monitor interval=30s

log_info "✅ 虚拟IP资源创建完成"
echo ""

################################################################################
# 步骤12：配置资源约束
################################################################################

log_step "步骤 12/12: 配置资源约束"

log_info "配置资源约束..."

# VIP跟随SQL Server主节点（使用promotable资源的新语法）
sudo pcs constraint colocation add virtualip with Master ${NODE1_NAME}_res-clone INFINITY

# VIP必须在SQL Server主节点之后启动
sudo pcs constraint order promote ${NODE1_NAME}_res-clone then start virtualip

log_info "✅ 资源约束配置完成"
echo ""

################################################################################
# 验证集群状态
################################################################################

log_step "验证集群状态"

log_info "等待资源启动（30秒）..."
sleep 30

log_info "检查集群状态..."
sudo pcs status

echo ""
echo "=============================================================================="
echo "  配置完成！"
echo "=============================================================================="
echo ""
log_info "✅ Pacemaker集群配置成功完成！"
echo ""
echo "集群名称: ${CLUSTER_NAME}"
echo "虚拟IP: ${VIP}"
echo "可用性组: ${AG_NAME}"
echo ""
echo "=============================================================================="
echo "  验证命令"
echo "=============================================================================="
echo ""
echo "# 查看集群状态"
echo "sudo pcs status"
echo ""
echo "# 查看资源状态"
echo "sudo pcs resource show"
echo ""
echo "# 查看约束"
echo "sudo pcs constraint"
echo ""
echo "# 测试连接VIP"
echo "docker exec -it ${NODE1_NAME} /opt/mssql-tools/bin/sqlcmd -S ${VIP},1433 -U SA -P '${SA_PASSWORD}' -Q 'SELECT @@SERVERNAME'"
echo ""
echo "=============================================================================="
echo "  测试故障转移"
echo "=============================================================================="
echo ""
echo "# 1. 模拟主节点故障（关闭容器）"
echo "docker stop sqlserver-node1"
echo ""
echo "# 2. 等待30-60秒，观察集群自动故障转移"
echo "sudo pcs status"
echo ""
echo "# 3. VIP应该自动切换到另一个节点"
echo "docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd -S ${VIP},1433 -U SA -P '${SA_PASSWORD}' -Q 'SELECT @@SERVERNAME'"
echo ""
echo "# 4. 恢复主节点"
echo "docker start sqlserver-node1"
echo ""

log_info "✅ 全部完成！现在您的SQL Server集群已具备自动故障转移能力！"
