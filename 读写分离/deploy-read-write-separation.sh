#!/bin/bash

###############################################################################
# SQL Server 2017 读写分离快速部署脚本
# 用途：在两台Docker服务器上自动部署SQL Server Always On可用性组
# 作者：AI助手
# 日期：2025-11-03
###############################################################################

set -e  # 遇到错误立即退出

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 配置参数（请根据实际环境修改）
PRIMARY_IP="192.168.1.10"
SECONDARY_IP="192.168.1.11"
SA_PASSWORD="YourStrong@Passw0rd"
DB_NAME="TestDB"
AG_NAME="AG_ReadScale"

# 打印函数
print_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

print_step() {
    echo -e "\n${GREEN}=== $1 ===${NC}\n"
}

# 检查是否为root用户
check_root() {
    if [ "$EUID" -ne 0 ]; then 
        print_error "请使用root用户运行此脚本"
        exit 1
    fi
}

# 检查Docker是否安装
check_docker() {
    print_step "检查Docker环境"
    if ! command -v docker &> /dev/null; then
        print_error "Docker未安装，请先安装Docker"
        exit 1
    fi
    print_success "Docker已安装: $(docker --version)"
}

# 检查网络连通性
check_network() {
    print_step "检查网络连通性"
    
    if ping -c 2 $PRIMARY_IP &> /dev/null; then
        print_success "主节点 $PRIMARY_IP 网络连通"
    else
        print_warning "无法ping通主节点 $PRIMARY_IP"
    fi
    
    if ping -c 2 $SECONDARY_IP &> /dev/null; then
        print_success "副节点 $SECONDARY_IP 网络连通"
    else
        print_warning "无法ping通副节点 $SECONDARY_IP"
    fi
}

# 部署SQL Server容器
deploy_container() {
    local SERVER_TYPE=$1  # primary 或 secondary
    local CONTAINER_NAME="sql-$SERVER_TYPE"
    local HOSTNAME="sql-$SERVER_TYPE"
    
    print_step "部署 $SERVER_TYPE 节点容器"
    
    # 检查容器是否已存在
    if docker ps -a | grep -q $CONTAINER_NAME; then
        print_warning "容器 $CONTAINER_NAME 已存在，是否删除并重新创建? (y/n)"
        read -r response
        if [[ "$response" =~ ^([yY][eE][sS]|[yY])$ ]]; then
            docker rm -f $CONTAINER_NAME
            print_info "已删除旧容器"
        else
            print_info "跳过容器部署"
            return
        fi
    fi
    
    # 创建数据目录
    mkdir -p /data/sqlserver/data
    mkdir -p /data/sqlserver/log
    mkdir -p /data/sqlserver/backup
    
    print_info "创建容器 $CONTAINER_NAME..."
    docker run -e "ACCEPT_EULA=Y" \
        -e "SA_PASSWORD=$SA_PASSWORD" \
        -e "MSSQL_PID=Standard" \
        -e "MSSQL_AGENT_ENABLED=true" \
        -p 1433:1433 \
        -v /data/sqlserver/data:/var/opt/mssql/data \
        -v /data/sqlserver/log:/var/opt/mssql/log \
        -v /data/sqlserver/backup:/var/opt/mssql/backup \
        --name $CONTAINER_NAME \
        --hostname $HOSTNAME \
        --restart always \
        -d mcr.microsoft.com/mssql/server:2017-latest
    
    print_info "等待SQL Server启动..."
    sleep 30
    
    # 检查容器状态
    if docker ps | grep -q $CONTAINER_NAME; then
        print_success "容器 $CONTAINER_NAME 启动成功"
    else
        print_error "容器 $CONTAINER_NAME 启动失败"
        docker logs $CONTAINER_NAME
        exit 1
    fi
}

# 执行SQL命令
execute_sql() {
    local CONTAINER=$1
    local SQL_COMMAND=$2
    
    docker exec $CONTAINER /opt/mssql-tools/bin/sqlcmd \
        -S localhost -U sa -P "$SA_PASSWORD" \
        -Q "$SQL_COMMAND" -b
}

# 在主节点配置Always On
configure_primary_alwayson() {
    print_step "配置主节点Always On"
    
    local CONTAINER="sql-primary"
    
    print_info "重启容器以启用Always On..."
    docker restart $CONTAINER
    sleep 30
    
    print_info "创建数据库主密钥..."
    execute_sql $CONTAINER "
    USE master;
    CREATE MASTER KEY ENCRYPTION BY PASSWORD = '$SA_PASSWORD';
    "
    
    print_info "创建证书..."
    execute_sql $CONTAINER "
    USE master;
    CREATE CERTIFICATE dbm_certificate 
        WITH SUBJECT = 'dbm certificate for primary';
    "
    
    print_info "备份证书..."
    execute_sql $CONTAINER "
    USE master;
    BACKUP CERTIFICATE dbm_certificate
        TO FILE = '/var/opt/mssql/backup/dbm_certificate.cer'
        WITH PRIVATE KEY (
            FILE = '/var/opt/mssql/backup/dbm_certificate.pvk',
            ENCRYPTION BY PASSWORD = '$SA_PASSWORD'
        );
    "
    
    print_info "创建镜像端点..."
    execute_sql $CONTAINER "
    USE master;
    CREATE ENDPOINT [Hadr_endpoint]
        STATE = STARTED
        AS TCP (LISTENER_PORT = 5022, LISTENER_IP = ALL)
        FOR DATA_MIRRORING (
            ROLE = ALL,
            AUTHENTICATION = CERTIFICATE dbm_certificate,
            ENCRYPTION = REQUIRED ALGORITHM AES
        );
    "
    
    print_success "主节点Always On配置完成"
}

# 导出证书
export_certificates() {
    print_step "导出证书文件"
    
    docker cp sql-primary:/var/opt/mssql/backup/dbm_certificate.cer /tmp/
    docker cp sql-primary:/var/opt/mssql/backup/dbm_certificate.pvk /tmp/
    
    print_success "证书已导出到 /tmp/"
    print_warning "请手动将证书复制到副节点服务器 $SECONDARY_IP:/tmp/"
    print_warning "命令示例: scp /tmp/dbm_certificate.* root@$SECONDARY_IP:/tmp/"
    
    echo ""
    read -p "证书复制完成后按回车继续..." 
}

# 在副节点配置Always On
configure_secondary_alwayson() {
    print_step "配置副节点Always On"
    
    local CONTAINER="sql-secondary"
    
    print_info "重启容器以启用Always On..."
    docker restart $CONTAINER
    sleep 30
    
    print_info "检查证书文件..."
    if [ ! -f /tmp/dbm_certificate.cer ] || [ ! -f /tmp/dbm_certificate.pvk ]; then
        print_error "证书文件不存在，请确保已从主节点复制证书到 /tmp/"
        exit 1
    fi
    
    print_info "复制证书到容器..."
    docker cp /tmp/dbm_certificate.cer $CONTAINER:/var/opt/mssql/backup/
    docker cp /tmp/dbm_certificate.pvk $CONTAINER:/var/opt/mssql/backup/
    
    print_info "创建数据库主密钥..."
    execute_sql $CONTAINER "
    USE master;
    CREATE MASTER KEY ENCRYPTION BY PASSWORD = '$SA_PASSWORD';
    "
    
    print_info "导入证书..."
    execute_sql $CONTAINER "
    USE master;
    CREATE CERTIFICATE dbm_certificate
        FROM FILE = '/var/opt/mssql/backup/dbm_certificate.cer'
        WITH PRIVATE KEY (
            FILE = '/var/opt/mssql/backup/dbm_certificate.pvk',
            DECRYPTION BY PASSWORD = '$SA_PASSWORD'
        );
    "
    
    print_info "创建镜像端点..."
    execute_sql $CONTAINER "
    USE master;
    CREATE ENDPOINT [Hadr_endpoint]
        STATE = STARTED
        AS TCP (LISTENER_PORT = 5022, LISTENER_IP = ALL)
        FOR DATA_MIRRORING (
            ROLE = ALL,
            AUTHENTICATION = CERTIFICATE dbm_certificate,
            ENCRYPTION = REQUIRED ALGORITHM AES
        );
    "
    
    print_success "副节点Always On配置完成"
}

# 创建可用性组
create_availability_group() {
    print_step "创建可用性组"
    
    print_info "在主节点创建可用性组 $AG_NAME..."
    execute_sql sql-primary "
    CREATE AVAILABILITY GROUP [$AG_NAME]
        WITH (
            AUTOMATED_BACKUP_PREFERENCE = PRIMARY,
            DB_FAILOVER = OFF,
            DTC_SUPPORT = NONE,
            CLUSTER_TYPE = NONE
        )
        FOR REPLICA ON
            N'sql-primary' WITH (
                ENDPOINT_URL = N'tcp://$PRIMARY_IP:5022',
                AVAILABILITY_MODE = ASYNCHRONOUS_COMMIT,
                SEEDING_MODE = AUTOMATIC,
                FAILOVER_MODE = MANUAL,
                SECONDARY_ROLE (ALLOW_CONNECTIONS = NO)
            ),
            N'sql-secondary' WITH (
                ENDPOINT_URL = N'tcp://$SECONDARY_IP:5022',
                AVAILABILITY_MODE = ASYNCHRONOUS_COMMIT,
                SEEDING_MODE = AUTOMATIC,
                FAILOVER_MODE = MANUAL,
                SECONDARY_ROLE (ALLOW_CONNECTIONS = READ_ONLY)
            );
    "
    
    sleep 5
    
    print_info "副节点加入可用性组..."
    execute_sql sql-secondary "
    ALTER AVAILABILITY GROUP [$AG_NAME] JOIN;
    ALTER AVAILABILITY GROUP [$AG_NAME] GRANT CREATE ANY DATABASE;
    "
    
    print_success "可用性组创建完成"
}

# 创建测试数据库
create_test_database() {
    print_step "创建测试数据库"
    
    print_info "创建数据库 $DB_NAME..."
    execute_sql sql-primary "
    CREATE DATABASE [$DB_NAME];
    ALTER DATABASE [$DB_NAME] SET RECOVERY FULL;
    BACKUP DATABASE [$DB_NAME] TO DISK = '/var/opt/mssql/backup/${DB_NAME}.bak';
    "
    
    sleep 5
    
    print_info "将数据库添加到可用性组..."
    execute_sql sql-primary "
    ALTER AVAILABILITY GROUP [$AG_NAME] ADD DATABASE [$DB_NAME];
    "
    
    sleep 10
    
    print_success "测试数据库创建完成"
}

# 验证配置
verify_configuration() {
    print_step "验证配置"
    
    print_info "检查可用性组状态..."
    docker exec sql-primary /opt/mssql-tools/bin/sqlcmd \
        -S localhost -U sa -P "$SA_PASSWORD" -Q "
    SELECT 
        ag.name AS AvailabilityGroup,
        ar.replica_server_name AS ReplicaServer,
        ars.role_desc AS Role,
        ars.connected_state_desc AS ConnectedState,
        ars.synchronization_health_desc AS SyncHealth
    FROM sys.availability_groups ag
    JOIN sys.availability_replicas ar ON ag.group_id = ar.group_id
    JOIN sys.dm_hadr_availability_replica_states ars ON ar.replica_id = ars.replica_id;
    " -W -h-1
    
    print_info "检查数据库同步状态..."
    docker exec sql-primary /opt/mssql-tools/bin/sqlcmd \
        -S localhost -U sa -P "$SA_PASSWORD" -Q "
    SELECT 
        ar.replica_server_name AS ReplicaServer,
        db_name(drs.database_id) AS DatabaseName,
        drs.synchronization_state_desc AS SyncState,
        drs.synchronization_health_desc AS SyncHealth
    FROM sys.dm_hadr_database_replica_states drs
    JOIN sys.availability_replicas ar ON drs.replica_id = ar.replica_id;
    " -W -h-1
}

# 打印连接信息
print_connection_info() {
    print_step "部署完成！"
    
    echo -e "${GREEN}读写分离连接信息：${NC}"
    echo ""
    echo -e "${BLUE}主节点连接（读写操作）：${NC}"
    echo "  服务器: $PRIMARY_IP,1433"
    echo "  数据库: $DB_NAME"
    echo "  用户: sa"
    echo "  密码: $SA_PASSWORD"
    echo "  连接字符串: Server=$PRIMARY_IP,1433;Database=$DB_NAME;User Id=sa;Password=$SA_PASSWORD;"
    echo ""
    echo -e "${BLUE}副节点连接（只读操作 - 数据采集使用）：${NC}"
    echo "  服务器: $SECONDARY_IP,1433"
    echo "  数据库: $DB_NAME"
    echo "  用户: sa"
    echo "  密码: $SA_PASSWORD"
    echo "  连接字符串: Server=$SECONDARY_IP,1433;Database=$DB_NAME;User Id=sa;Password=$SA_PASSWORD;ApplicationIntent=ReadOnly;"
    echo ""
    echo -e "${YELLOW}重要提醒：${NC}"
    echo "  1. 数据采集程序应连接到副节点（$SECONDARY_IP）"
    echo "  2. 所有写操作必须连接到主节点（$PRIMARY_IP）"
    echo "  3. 副节点数据可能有毫秒级延迟"
    echo "  4. 定期监控可用性组状态"
    echo ""
}

# 创建监控脚本
create_monitor_script() {
    print_step "创建监控脚本"
    
    cat > /usr/local/bin/monitor-ag.sh << 'EOF'
#!/bin/bash

echo "=== SQL Server 可用性组状态监控 ==="
echo "检查时间: $(date)"
echo ""

docker exec sql-primary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd' -Q "
SELECT 
    ag.name AS AG_Name,
    ar.replica_server_name AS Replica,
    ars.role_desc AS Role,
    ars.connected_state_desc AS Connected,
    ars.synchronization_health_desc AS SyncHealth
FROM sys.availability_groups ag
JOIN sys.availability_replicas ar ON ag.group_id = ar.group_id
JOIN sys.dm_hadr_availability_replica_states ars ON ar.replica_id = ars.replica_id;
" -h-1 -W

echo ""
echo "=== 数据库同步状态 ==="
docker exec sql-primary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd' -Q "
SELECT 
    ar.replica_server_name AS Replica,
    db_name(drs.database_id) AS DatabaseName,
    drs.synchronization_state_desc AS SyncState,
    drs.log_send_queue_size AS LogQueueKB,
    drs.redo_queue_size AS RedoQueueKB
FROM sys.dm_hadr_database_replica_states drs
JOIN sys.availability_replicas ar ON drs.replica_id = ar.replica_id;
" -h-1 -W
EOF
    
    sed -i "s/YourStrong@Passw0rd/$SA_PASSWORD/g" /usr/local/bin/monitor-ag.sh
    chmod +x /usr/local/bin/monitor-ag.sh
    
    print_success "监控脚本已创建: /usr/local/bin/monitor-ag.sh"
    print_info "运行命令查看状态: /usr/local/bin/monitor-ag.sh"
}

# 主函数
main() {
    echo -e "${GREEN}"
    echo "###############################################################################"
    echo "#                                                                             #"
    echo "#         SQL Server 2017 读写分离快速部署脚本                                #"
    echo "#                                                                             #"
    echo "###############################################################################"
    echo -e "${NC}"
    
    print_warning "请确认以下配置信息："
    echo "  主节点IP: $PRIMARY_IP"
    echo "  副节点IP: $SECONDARY_IP"
    echo "  SA密码: $SA_PASSWORD"
    echo "  数据库名: $DB_NAME"
    echo ""
    read -p "配置正确？继续部署？(y/n) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_info "部署已取消，请修改脚本中的配置参数"
        exit 0
    fi
    
    # 检测当前服务器角色
    CURRENT_IP=$(hostname -I | awk '{print $1}')
    print_info "当前服务器IP: $CURRENT_IP"
    
    if [ "$CURRENT_IP" == "$PRIMARY_IP" ]; then
        SERVER_ROLE="primary"
        print_info "检测到主节点服务器"
    elif [ "$CURRENT_IP" == "$SECONDARY_IP" ]; then
        SERVER_ROLE="secondary"
        print_info "检测到副节点服务器"
    else
        print_warning "无法自动检测服务器角色，请手动选择："
        echo "1) 主节点 (Primary)"
        echo "2) 副节点 (Secondary)"
        read -p "请选择 (1/2): " choice
        case $choice in
            1) SERVER_ROLE="primary" ;;
            2) SERVER_ROLE="secondary" ;;
            *) print_error "无效选择"; exit 1 ;;
        esac
    fi
    
    check_root
    check_docker
    check_network
    
    if [ "$SERVER_ROLE" == "primary" ]; then
        # 主节点部署流程
        deploy_container "primary"
        configure_primary_alwayson
        export_certificates
        create_availability_group
        create_test_database
        verify_configuration
        create_monitor_script
        print_connection_info
    else
        # 副节点部署流程
        deploy_container "secondary"
        configure_secondary_alwayson
        print_success "副节点配置完成，请在主节点创建可用性组"
    fi
    
    print_success "部署脚本执行完成！"
}

# 执行主函数
main
