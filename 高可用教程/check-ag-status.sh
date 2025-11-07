#!/bin/bash
################################################################################
# 快速检查可用性组状态
################################################################################

echo "请输入SA密码:"
read -s SA_PASSWORD

CONTAINER_NAME=$(docker ps --format "{{.Names}}" | grep "^sqlserver-node" | head -n1)

if [ -z "$CONTAINER_NAME" ]; then
    echo "错误: 未找到SQL Server容器"
    exit 1
fi

echo ""
echo "容器: $CONTAINER_NAME"
echo ""
echo "========== 可用性组状态 =========="

docker exec $CONTAINER_NAME /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "$SA_PASSWORD" <<'EOF'
SELECT 
    ag.name AS [可用性组],
    ar.replica_server_name AS [服务器],
    ISNULL(ars.role_desc, 'DISCONNECTED') AS [角色],
    ISNULL(ars.connected_state_desc, 'DISCONNECTED') AS [连接状态],
    ISNULL(ars.synchronization_health_desc, 'NOT HEALTHY') AS [同步健康]
FROM sys.availability_groups ag
JOIN sys.availability_replicas ar ON ag.group_id = ar.group_id
LEFT JOIN sys.dm_hadr_availability_replica_states ars ON ar.replica_id = ars.replica_id
ORDER BY ar.replica_server_name;
GO
EOF

echo ""
echo "========== 当前节点信息 =========="
docker exec $CONTAINER_NAME /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "$SA_PASSWORD" <<'EOF'
SELECT 
    @@SERVERNAME AS [服务器名],
    SERVERPROPERTY('IsHadrEnabled') AS [AlwaysOn已启用],
    (SELECT role_desc FROM sys.dm_hadr_availability_replica_states WHERE is_local = 1) AS [当前角色]
GO
EOF
