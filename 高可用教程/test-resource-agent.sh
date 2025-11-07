#!/bin/bash
################################################################################
# 测试资源代理在所有节点上的行为
################################################################################

echo "=========================================="
echo "  资源代理测试工具"
echo "=========================================="
echo ""

read -sp "请输入SA密码: " SA_PASSWORD
echo ""
read -p "请输入可用性组名称 [默认: AG_SQLServer]: " AG_NAME
AG_NAME=${AG_NAME:-AG_SQLServer}

echo ""
echo "=========================================="
echo "  测试 Node1 (本地)"
echo "=========================================="

CONTAINER=$(docker ps --format "{{.Names}}" | grep "^sqlserver-node" | head -n1)
echo "容器: $CONTAINER"

if [ -n "$CONTAINER" ]; then
    # 测试SQL连接
    echo -n "SQL连接测试: "
    if docker exec ${CONTAINER} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "$SA_PASSWORD" -Q "SELECT 1" -h -1 >/dev/null 2>&1; then
        echo "✅ 成功"
    else
        echo "❌ 失败"
    fi
    
    # 检查可用性组是否存在
    echo -n "可用性组检查: "
    AG_EXISTS=$(docker exec ${CONTAINER} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "$SA_PASSWORD" -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.availability_groups WHERE name = '${AG_NAME}'" -h -1 2>/dev/null | tr -d '[:space:]')
    if [ "$AG_EXISTS" = "1" ]; then
        echo "✅ 存在"
    else
        echo "❌ 不存在 (返回: $AG_EXISTS)"
    fi
    
    # 获取角色
    echo -n "当前角色: "
    ROLE=$(docker exec ${CONTAINER} /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P "$SA_PASSWORD" -Q "SET NOCOUNT ON; SELECT role_desc FROM sys.dm_hadr_availability_replica_states WHERE group_id = (SELECT group_id FROM sys.availability_groups WHERE name = '${AG_NAME}') AND is_local = 1" -h -1 2>/dev/null | tr -d '[:space:]')
    echo "[$ROLE]"
    
    # 判断应该返回的OCF状态
    case "$ROLE" in
        PRIMARY|Primary)
            echo "应返回: OCF_RUNNING_MASTER (8)"
            ;;
        SECONDARY|Secondary)
            echo "应返回: OCF_SUCCESS (0)"
            ;;
        RESOLVING|Resolving)
            echo "应返回: OCF_SUCCESS (0) - 作为从节点"
            ;;
        *)
            echo "应返回: OCF_NOT_RUNNING (7)"
            ;;
    esac
fi

echo ""
echo "=========================================="
echo "  手动测试资源代理"
echo "=========================================="
echo ""
echo "在每个节点上运行以下命令测试："
echo ""
echo "OCF_RESKEY_ag_name=\"$AG_NAME\" \\"
echo "OCF_RESKEY_login=\"SA\" \\"
echo "OCF_RESKEY_passwd=\"$SA_PASSWORD\" \\"
echo "OCF_ROOT=/usr/lib/ocf \\"
echo "/usr/lib/ocf/resource.d/mssql/ag monitor"
echo ""
echo "返回值说明："
echo "  0 (OCF_SUCCESS) = 资源运行正常（从节点）"
echo "  7 (OCF_NOT_RUNNING) = 资源未运行"
echo "  8 (OCF_RUNNING_MASTER) = 资源运行正常（主节点）"
echo ""

read -p "是否在本地执行测试? (y/n): " TEST_LOCAL
if [ "$TEST_LOCAL" = "y" ] || [ "$TEST_LOCAL" = "Y" ]; then
    echo ""
    echo "执行测试..."
    OCF_RESKEY_ag_name="$AG_NAME" \
    OCF_RESKEY_login="SA" \
    OCF_RESKEY_passwd="$SA_PASSWORD" \
    OCF_ROOT=/usr/lib/ocf \
    /usr/lib/ocf/resource.d/mssql/ag monitor
    
    EXIT_CODE=$?
    echo ""
    echo "返回码: $EXIT_CODE"
    
    case $EXIT_CODE in
        0)
            echo "✅ OCF_SUCCESS - 资源作为从节点运行"
            ;;
        7)
            echo "❌ OCF_NOT_RUNNING - 资源未运行"
            ;;
        8)
            echo "✅ OCF_RUNNING_MASTER - 资源作为主节点运行"
            ;;
        *)
            echo "⚠️  未知返回码: $EXIT_CODE"
            ;;
    esac
fi

echo ""
echo "=========================================="
echo "  查看资源代理日志"
echo "=========================================="
echo ""
echo "查看资源代理输出的日志："
sudo journalctl -u pacemaker --since "5 minutes ago" | grep -i "ocf\|mssql\|ag" | tail -20
