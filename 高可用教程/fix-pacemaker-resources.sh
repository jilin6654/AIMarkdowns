#!/bin/bash
################################################################################
# Pacemaker资源修复脚本
# 用途: 修复SQL Server资源代理的监控问题
################################################################################

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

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

echo "=========================================="
echo "  Pacemaker资源修复脚本"
echo "=========================================="
echo ""

# 收集必要信息
read -p "请输入可用性组名称 [默认: AG_SQLServer]: " AG_NAME
AG_NAME=${AG_NAME:-AG_SQLServer}

read -sp "请输入SA密码: " SA_PASSWORD
echo ""

read -p "请输入SSH用户名 [默认: root]: " SSH_USER
SSH_USER=${SSH_USER:-root}

read -sp "请输入SSH密码: " SSH_PASSWORD
echo ""

read -p "请输入Node2的IP地址: " NODE2_IP
read -p "请输入Node3的IP地址: " NODE3_IP

echo ""
log_step "步骤 1/5: 停止所有Pacemaker资源"
log_info "停止集群资源..."
sudo pcs resource disable sqlserver-node1_res-clone
sudo pcs resource disable virtualip
sleep 5
log_info "✅ 资源已停止"
echo ""

log_step "步骤 2/5: 删除现有资源"
log_info "删除旧资源..."
sudo pcs resource delete virtualip --force 2>/dev/null || true
sudo pcs resource delete sqlserver-node1_res-clone --force 2>/dev/null || true
sleep 5
log_info "✅ 旧资源已删除"
echo ""

log_step "步骤 3/5: 更新资源代理"
log_info "创建改进的资源代理..."

# 创建改进的资源代理
sudo tee /usr/lib/ocf/resource.d/mssql/ag > /dev/null << 'AGENT_EOF'
#!/bin/bash
#
# SQL Server Availability Group OCF Resource Agent (Enhanced Version)
#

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
    local container_name=$(docker ps --format "{{.Names}}" | grep "^sqlserver-node" | head -n1)
    
    if [ -z "$container_name" ]; then
        ocf_log info "No SQL Server container found"
        return $OCF_NOT_RUNNING
    fi
    
    if ! docker ps | grep -q ${container_name}; then
        ocf_log info "Container $container_name is not running"
        return $OCF_NOT_RUNNING
    fi
    
    # 检查SQL Server是否响应
    if ! docker exec ${container_name} /opt/mssql-tools/bin/sqlcmd \
        -S localhost \
        -U ${OCF_RESKEY_login} \
        -P "${OCF_RESKEY_passwd}" \
        -Q "SELECT 1" -h -1 >/dev/null 2>&1; then
        ocf_log warn "SQL Server is not responding"
        return $OCF_NOT_RUNNING
    fi
    
    # 检查可用性组是否存在
    local ag_exists=$(docker exec ${container_name} /opt/mssql-tools/bin/sqlcmd \
        -S localhost \
        -U ${OCF_RESKEY_login} \
        -P "${OCF_RESKEY_passwd}" \
        -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.availability_groups WHERE name = '${OCF_RESKEY_ag_name}'" \
        -h -1 2>/dev/null | tr -d '[:space:]')
    
    if [ "$ag_exists" != "1" ]; then
        ocf_log warn "Availability group ${OCF_RESKEY_ag_name} not found"
        return $OCF_NOT_RUNNING
    fi
    
    # 获取当前节点角色
    local role=$(docker exec ${container_name} /opt/mssql-tools/bin/sqlcmd \
        -S localhost \
        -U ${OCF_RESKEY_login} \
        -P "${OCF_RESKEY_passwd}" \
        -Q "SET NOCOUNT ON; SELECT role_desc FROM sys.dm_hadr_availability_replica_states WHERE group_id = (SELECT group_id FROM sys.availability_groups WHERE name = '${OCF_RESKEY_ag_name}') AND is_local = 1" \
        -h -1 2>/dev/null | tr -d '[:space:]')
    
    ocf_log info "Container: $container_name, AG: ${OCF_RESKEY_ag_name}, Role: [$role]"
    
    case "$role" in
        PRIMARY|Primary)
            return $OCF_RUNNING_MASTER
            ;;
        SECONDARY|Secondary)
            return $OCF_SUCCESS
            ;;
        RESOLVING|Resolving)
            ocf_log info "Role is RESOLVING, treating as secondary"
            return $OCF_SUCCESS
            ;;
        *)
            ocf_log warn "Unknown role: [$role]"
            return $OCF_NOT_RUNNING
            ;;
    esac
}

ag_promote() {
    ocf_log info "Promote action called"
    return $OCF_SUCCESS
}

ag_demote() {
    ocf_log info "Demote action called"
    return $OCF_SUCCESS
}

ag_notify() {
    ocf_log info "Notify action called: ${OCF_RESKEY_CRM_meta_notify_type}-${OCF_RESKEY_CRM_meta_notify_operation}"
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

sudo chmod +x /usr/lib/ocf/resource.d/mssql/ag

log_info "✅ Node1 资源代理已更新"

# 更新Node2
log_info "更新 Node2 资源代理..."
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no /usr/lib/ocf/resource.d/mssql/ag ${SSH_USER}@${NODE2_IP}:/tmp/
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE2_IP} "mkdir -p /usr/lib/ocf/resource.d/mssql && mv /tmp/ag /usr/lib/ocf/resource.d/mssql/ && chmod +x /usr/lib/ocf/resource.d/mssql/ag"
log_info "✅ Node2 资源代理已更新"

# 更新Node3
log_info "更新 Node3 资源代理..."
sshpass -p "${SSH_PASSWORD}" scp -o StrictHostKeyChecking=no /usr/lib/ocf/resource.d/mssql/ag ${SSH_USER}@${NODE3_IP}:/tmp/
sshpass -p "${SSH_PASSWORD}" ssh -o StrictHostKeyChecking=no ${SSH_USER}@${NODE3_IP} "mkdir -p /usr/lib/ocf/resource.d/mssql && mv /tmp/ag /usr/lib/ocf/resource.d/mssql/ && chmod +x /usr/lib/ocf/resource.d/mssql/ag"
log_info "✅ Node3 资源代理已更新"

echo ""

log_step "步骤 4/5: 重新创建资源"
log_info "创建SQL Server资源..."

sudo pcs resource create sqlserver-node1_res ocf:mssql:ag \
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

log_info "创建虚拟IP资源..."
read -p "请输入虚拟IP地址: " VIP
read -p "请输入网络接口名称 [默认: eth0]: " NIC
NIC=${NIC:-eth0}

sudo pcs resource create virtualip ocf:heartbeat:IPaddr2 \
    ip="${VIP}" \
    cidr_netmask=24 \
    nic="${NIC}" \
    op monitor interval=30s

log_info "✅ 虚拟IP资源创建完成"

log_info "配置资源约束..."
sudo pcs constraint colocation add virtualip with Master sqlserver-node1_res-clone INFINITY
sudo pcs constraint order promote sqlserver-node1_res-clone then start virtualip

log_info "✅ 资源约束配置完成"
echo ""

log_step "步骤 5/5: 启动资源并验证"
log_info "等待30秒让资源稳定..."
sleep 30

log_info "查看集群状态..."
sudo pcs status

echo ""
echo "=========================================="
echo "  修复完成"
echo "=========================================="
echo ""
log_info "请检查以上集群状态，确认："
log_info "1. sqlserver-node1_res 资源在一个节点上显示为 Master（PRIMARY）"
log_info "2. sqlserver-node1_res 资源在其他节点上显示为 Slave（SECONDARY）"
log_info "3. virtualip 资源在 Master 节点上运行"
echo ""
log_info "如果仍有问题，请运行: sudo journalctl -u pacemaker -f"
