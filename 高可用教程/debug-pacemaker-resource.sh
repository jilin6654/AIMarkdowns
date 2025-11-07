#!/bin/bash
################################################################################
# Pacemaker 资源故障排查脚本
# 用途: 诊断 SQL Server 资源代理问题
################################################################################

set +e  # 不自动退出，以便捕获所有错误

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

echo "=============================================================================="
echo "  Pacemaker SQL Server 资源故障排查"
echo "=============================================================================="
echo ""

# 1. 检查集群状态
log_step "步骤 1/8: 检查集群状态"
sudo pcs status
echo ""

# 2. 检查资源失败详情
log_step "步骤 2/8: 检查资源失败详情"
sudo pcs resource failcount show sqlserver-node1_res-clone
echo ""

# 3. 检查 Docker 容器
log_step "步骤 3/8: 检查 Docker 容器状态"
log_info "查找 SQL Server 容器..."
CONTAINER_NAME=$(docker ps --format "{{.Names}}" | grep "^sqlserver-node" | head -n1)
if [ -z "$CONTAINER_NAME" ]; then
    log_error "未找到运行中的 SQL Server 容器"
    log_info "所有容器列表："
    docker ps -a
else
    log_info "找到容器: ${CONTAINER_NAME}"
    docker ps | grep ${CONTAINER_NAME}
fi
echo ""

# 4. 测试 SQL Server 连接
log_step "步骤 4/8: 测试 SQL Server 连接"
if [ -n "$CONTAINER_NAME" ]; then
    read -sp "请输入 SA 密码: " SA_PASS
    echo ""
    
    log_info "测试连接到 SQL Server..."
    docker exec ${CONTAINER_NAME} /opt/mssql-tools/bin/sqlcmd \
        -S localhost -U SA -P "${SA_PASS}" \
        -Q "SELECT @@VERSION" 2>&1
    
    if [ $? -eq 0 ]; then
        log_info "✅ SQL Server 连接成功"
    else
        log_error "❌ SQL Server 连接失败"
    fi
fi
echo ""

# 5. 检查可用性组状态
log_step "步骤 5/8: 检查可用性组状态"
if [ -n "$CONTAINER_NAME" ] && [ -n "$SA_PASS" ]; then
    log_info "查询可用性组..."
    docker exec ${CONTAINER_NAME} /opt/mssql-tools/bin/sqlcmd \
        -S localhost -U SA -P "${SA_PASS}" \
        -Q "SELECT name, primary_replica, primary_recovery_health_desc FROM sys.dm_hadr_availability_group_states ags INNER JOIN sys.availability_groups ag ON ag.group_id = ags.group_id" 2>&1
    
    echo ""
    log_info "查询副本状态..."
    docker exec ${CONTAINER_NAME} /opt/mssql-tools/bin/sqlcmd \
        -S localhost -U SA -P "${SA_PASS}" \
        -Q "SELECT replica_server_name, role_desc, operational_state_desc, connected_state_desc, synchronization_health_desc FROM sys.dm_hadr_availability_replica_states" 2>&1
    
    echo ""
    log_info "查询本地副本角色..."
    ROLE=$(docker exec ${CONTAINER_NAME} /opt/mssql-tools/bin/sqlcmd \
        -S localhost -U SA -P "${SA_PASS}" \
        -h -1 \
        -Q "SET NOCOUNT ON; SELECT role_desc FROM sys.dm_hadr_availability_replica_states WHERE is_local = 1" 2>/dev/null | tr -d ' \r\n')
    
    if [ -n "$ROLE" ]; then
        log_info "当前节点角色: ${ROLE}"
    else
        log_error "无法获取当前节点角色"
    fi
fi
echo ""

# 6. 测试资源代理
log_step "步骤 6/8: 测试资源代理"
if [ -n "$SA_PASS" ]; then
    log_info "手动执行资源代理 monitor 操作..."
    
    read -p "请输入可用性组名称 [默认: AG_SQLServer]: " AG_NAME
    AG_NAME=${AG_NAME:-AG_SQLServer}
    
    sudo OCF_RESKEY_ag_name="${AG_NAME}" \
         OCF_RESKEY_login="SA" \
         OCF_RESKEY_passwd="${SA_PASS}" \
         OCF_ROOT=/usr/lib/ocf \
         /usr/lib/ocf/resource.d/mssql/ag monitor
    
    RETURN_CODE=$?
    log_info "资源代理返回码: ${RETURN_CODE}"
    
    case $RETURN_CODE in
        0)
            log_info "✅ OCF_SUCCESS (0) - 资源运行正常（SECONDARY）"
            ;;
        8)
            log_info "✅ OCF_RUNNING_MASTER (8) - 资源运行正常（PRIMARY）"
            ;;
        7)
            log_warn "⚠️  OCF_NOT_RUNNING (7) - 资源未运行"
            ;;
        *)
            log_error "❌ 未知返回码: ${RETURN_CODE}"
            ;;
    esac
fi
echo ""

# 7. 查看 Pacemaker 日志
log_step "步骤 7/8: 查看 Pacemaker 日志（最近50条）"
sudo journalctl -u pacemaker -n 50 --no-pager | grep -E "(sqlserver|ERROR|WARN)"
echo ""

# 8. 查看资源代理脚本
log_step "步骤 8/8: 检查资源代理脚本"
if [ -f /usr/lib/ocf/resource.d/mssql/ag ]; then
    log_info "资源代理文件存在"
    log_info "文件权限:"
    ls -lh /usr/lib/ocf/resource.d/mssql/ag
    
    echo ""
    log_info "ag_monitor() 函数内容:"
    sed -n '/^ag_monitor()/,/^}/p' /usr/lib/ocf/resource.d/mssql/ag
else
    log_error "资源代理文件不存在: /usr/lib/ocf/resource.d/mssql/ag"
fi
echo ""

echo "=============================================================================="
echo "  常见问题和解决方案"
echo "=============================================================================="
echo ""
echo "1. 如果返回码异常（不是 0, 7, 8）："
echo "   sudo pcs resource cleanup sqlserver-node1_res-clone"
echo ""
echo "2. 如果 AG 状态不正确："
echo "   检查 SQL Server Always On 配置"
echo "   确认所有节点的 AG 已正确配置"
echo ""
echo "3. 如果容器未找到："
echo "   确认容器名称匹配 'sqlserver-node*' 模式"
echo ""
echo "4. 如果需要重新创建资源："
echo "   sudo pcs resource delete sqlserver-node1_res-clone"
echo "   # 然后重新创建资源"
echo ""
echo "5. 查看完整 Pacemaker 日志："
echo "   sudo journalctl -u pacemaker -f"
echo ""

log_info "✅ 故障排查完成！"
