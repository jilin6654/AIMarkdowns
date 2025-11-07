#!/bin/bash
################################################################################
# 完整的Pacemaker资源配置优化脚本
################################################################################

set -e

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

log_step() {
    echo -e "${BLUE}[STEP]${NC} $1"
}

echo "=========================================="
echo "  Pacemaker资源配置优化"
echo "=========================================="
echo ""

log_step "步骤 1/7: 停止所有资源"
sudo pcs resource disable sqlserver-node1_res-clone 2>/dev/null || true
sudo pcs resource disable virtualip 2>/dev/null || true
sleep 5
log_info "✅ 资源已停止"
echo ""

log_step "步骤 2/7: 清理所有失败状态"
sudo pcs resource cleanup sqlserver-node1_res 2>/dev/null || true
sudo pcs resource cleanup virtualip 2>/dev/null || true
sleep 3
log_info "✅ 失败状态已清理"
echo ""

log_step "步骤 3/7: 配置集群属性"
log_info "设置集群属性..."

# 禁用STONITH
sudo pcs property set stonith-enabled=false

# 设置无quorum策略
sudo pcs property set no-quorum-policy=ignore

# 设置资源粘性（避免不必要的迁移）
sudo pcs resource defaults update resource-stickiness=200

# 设置迁移阈值
sudo pcs resource defaults update migration-threshold=3

log_info "✅ 集群属性配置完成"
echo ""

log_step "步骤 4/7: 优化资源监控配置"
log_info "更新SQL Server资源的监控操作..."

# 删除现有的监控操作
sudo pcs resource op remove sqlserver-node1_res monitor 2>/dev/null || true

# 添加新的监控操作，增加超时时间和失败阈值
sudo pcs resource op add sqlserver-node1_res monitor interval=10s timeout=90s role=Master on-fail=restart
sudo pcs resource op add sqlserver-node1_res monitor interval=11s timeout=90s role=Slave on-fail=restart

log_info "✅ 监控配置已优化"
echo ""

log_step "步骤 5/7: 配置资源元数据"
log_info "设置资源元数据..."

# 设置资源失败后的行为
sudo pcs resource meta sqlserver-node1_res-clone failure-timeout=60s

log_info "✅ 资源元数据配置完成"
echo ""

log_step "步骤 6/7: 验证配置"
log_info "当前集群属性："
sudo pcs property show
echo ""

log_info "当前资源默认值："
sudo pcs resource defaults
echo ""

log_info "SQL Server资源配置："
sudo pcs resource config sqlserver-node1_res-clone
echo ""

log_step "步骤 7/7: 启动资源"
log_info "启动SQL Server资源..."
sudo pcs resource enable sqlserver-node1_res-clone

log_info "等待30秒让资源稳定..."
for i in {30..1}; do
    echo -ne "\r等待 $i 秒...  "
    sleep 1
done
echo ""
echo ""

log_info "启动虚拟IP资源..."
sudo pcs resource enable virtualip

log_info "等待10秒..."
sleep 10
echo ""

echo "=========================================="
echo "  当前集群状态"
echo "=========================================="
sudo pcs status
echo ""

echo "=========================================="
echo "  下一步操作"
echo "=========================================="
echo ""
echo "1. 如果资源仍然失败，运行："
echo "   ./test-resource-agent.sh"
echo ""
echo "2. 如果需要重新清理并启动："
echo "   ./cleanup-and-restart.sh"
echo ""
echo "3. 查看实时日志："
echo "   sudo journalctl -u pacemaker -f"
echo ""
echo "4. 测试虚拟IP："
echo "   ping 172.21.1.220"
echo ""
echo "5. 测试SQL连接到VIP："
echo "   docker exec sqlserver-node1 /opt/mssql-tools/bin/sqlcmd -S 172.21.1.220,1433 -U SA -P 'YourPassword' -Q 'SELECT @@SERVERNAME'"
echo ""
