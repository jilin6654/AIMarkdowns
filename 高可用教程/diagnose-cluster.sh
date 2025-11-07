#!/bin/bash
################################################################################
# Pacemaker集群诊断脚本
# 用途: 诊断Pacemaker资源失败的原因
################################################################################

echo "=========================================="
echo "  Pacemaker集群诊断工具"
echo "=========================================="
echo ""

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "1. 检查本地SQL Server容器状态..."
CONTAINER_NAME=$(docker ps --format "{{.Names}}" | grep "^sqlserver-node" | head -n1)
if [ -z "$CONTAINER_NAME" ]; then
    echo -e "${RED}❌ 未找到SQL Server容器${NC}"
else
    echo -e "${GREEN}✅ 找到容器: $CONTAINER_NAME${NC}"
    docker ps --filter "name=$CONTAINER_NAME" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
fi
echo ""

echo "2. 检查SQL Server连接..."
read -sp "请输入SA密码: " SA_PASSWORD
echo ""

if [ -n "$CONTAINER_NAME" ]; then
    if docker exec $CONTAINER_NAME /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "$SA_PASSWORD" -Q "SELECT @@VERSION" >/dev/null 2>&1; then
        echo -e "${GREEN}✅ SQL Server可以连接${NC}"
    else
        echo -e "${RED}❌ SQL Server连接失败${NC}"
        exit 1
    fi
fi
echo ""

echo "3. 检查Always On状态..."
HADR_STATUS=$(docker exec $CONTAINER_NAME /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "$SA_PASSWORD" -Q "SET NOCOUNT ON; SELECT SERVERPROPERTY('IsHadrEnabled')" -h -1 2>/dev/null | tr -d '[:space:]')
if [ "$HADR_STATUS" = "1" ]; then
    echo -e "${GREEN}✅ Always On已启用${NC}"
else
    echo -e "${RED}❌ Always On未启用${NC}"
    exit 1
fi
echo ""

echo "4. 检查可用性组..."
read -p "请输入可用性组名称 [默认: AG_SQLServer]: " AG_NAME
AG_NAME=${AG_NAME:-AG_SQLServer}

docker exec $CONTAINER_NAME /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "$SA_PASSWORD" <<EOF
SELECT 
    ag.name AS AG_Name,
    ar.replica_server_name AS Server_Name,
    ar.availability_mode_desc AS Availability_Mode,
    ars.role_desc AS Current_Role,
    ars.connected_state_desc AS Connection_State,
    ars.synchronization_health_desc AS Sync_Health
FROM sys.availability_groups ag
JOIN sys.availability_replicas ar ON ag.group_id = ar.group_id
LEFT JOIN sys.dm_hadr_availability_replica_states ars ON ar.replica_id = ars.replica_id
WHERE ag.name = '${AG_NAME}'
ORDER BY ar.replica_server_name;
GO
EOF
echo ""

echo "5. 检查当前节点的角色..."
ROLE=$(docker exec $CONTAINER_NAME /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "$SA_PASSWORD" -h -1 -Q "SET NOCOUNT ON; SELECT role_desc FROM sys.dm_hadr_availability_replica_states WHERE group_id = (SELECT group_id FROM sys.availability_groups WHERE name = '${AG_NAME}') AND is_local = 1" 2>/dev/null | tr -d ' \r\n')

if [ -n "$ROLE" ]; then
    echo -e "${GREEN}✅ 当前节点角色: $ROLE${NC}"
else
    echo -e "${RED}❌ 无法获取节点角色${NC}"
    echo "可能的原因："
    echo "  1. 节点未加入可用性组"
    echo "  2. 可用性组配置有问题"
    echo "  3. SQL查询语法问题"
fi
echo ""

echo "6. 测试资源代理监控命令..."
echo "模拟Pacemaker资源代理的监控逻辑..."

# 模拟资源代理的监控命令
TEST_ROLE=$(docker exec $CONTAINER_NAME /opt/mssql-tools/bin/sqlcmd \
    -S localhost \
    -U SA \
    -P "$SA_PASSWORD" \
    -h -1 \
    -Q "SET NOCOUNT ON; SELECT role_desc FROM sys.dm_hadr_availability_replica_states WHERE group_id = (SELECT group_id FROM sys.availability_groups WHERE name = '${AG_NAME}') AND is_local = 1" 2>/dev/null | tr -d ' \r\n')

echo "资源代理查询结果: [$TEST_ROLE]"

if [ "$TEST_ROLE" = "PRIMARY" ]; then
    echo -e "${GREEN}✅ 应返回: OCF_RUNNING_MASTER (主节点)${NC}"
elif [ "$TEST_ROLE" = "SECONDARY" ]; then
    echo -e "${GREEN}✅ 应返回: OCF_SUCCESS (从节点)${NC}"
else
    echo -e "${RED}❌ 无法识别角色，资源代理会返回: OCF_NOT_RUNNING${NC}"
fi
echo ""

echo "7. 检查Pacemaker资源配置..."
sudo pcs resource show sqlserver-node1_res-clone
echo ""

echo "8. 查看Pacemaker日志（最近20行）..."
sudo journalctl -u pacemaker -n 20 --no-pager
echo ""

echo "=========================================="
echo "  诊断完成"
echo "=========================================="
echo ""
echo "如果发现问题，请根据以上信息进行修复"
