#!/bin/bash
################################################################################
# 清理Pacemaker资源失败状态并重启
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

log_step() {
    echo -e "${BLUE}[STEP]${NC} $1"
}

echo "=========================================="
echo "  清理并重启Pacemaker资源"
echo "=========================================="
echo ""

log_step "步骤 1/6: 清理所有节点的资源失败状态"
log_info "清理 172.21.1.221 的失败计数..."
sudo pcs resource cleanup sqlserver-node1_res 172.21.1.221

log_info "清理 172.21.1.222 的失败计数..."
sudo pcs resource cleanup sqlserver-node1_res 172.21.1.222

log_info "清理 172.21.1.223 的失败计数..."
sudo pcs resource cleanup sqlserver-node1_res 172.21.1.223

log_info "✅ 失败状态已清理"
sleep 5
echo ""

log_step "步骤 2/6: 停止所有资源"
sudo pcs resource disable sqlserver-node1_res-clone
sudo pcs resource disable virtualip
sleep 5
log_info "✅ 资源已停止"
echo ""

log_step "步骤 3/6: 确认集群节点状态"
sudo pcs status nodes
echo ""

log_step "步骤 4/6: 启动SQL Server资源"
sudo pcs resource enable sqlserver-node1_res-clone
log_info "等待20秒让资源启动并检测角色..."
sleep 20
echo ""

log_step "步骤 5/6: 检查资源状态"
sudo pcs resource show sqlserver-node1_res-clone
echo ""
sudo pcs status resources
echo ""

log_step "步骤 6/6: 启动虚拟IP资源"
sudo pcs resource enable virtualip
log_info "等待10秒..."
sleep 10
echo ""

echo "=========================================="
echo "  最终集群状态"
echo "=========================================="
sudo pcs status
echo ""

echo "=========================================="
echo "  验证步骤"
echo "=========================================="
echo ""
echo "1. 检查资源是否有 Master 节点："
echo "   sudo pcs status | grep Master"
echo ""
echo "2. 查看详细的资源状态："
echo "   sudo pcs resource show"
echo ""
echo "3. 如果还有失败，查看日志："
echo "   sudo journalctl -u pacemaker -n 50"
echo ""
echo "4. 测试虚拟IP是否可访问："
echo "   ping 172.21.1.220"
echo ""
