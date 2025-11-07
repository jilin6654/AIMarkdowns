# Docker环境SQL Server 2017读写分离部署指南

## 一、方案概述

### 1.1 架构说明
本方案基于SQL Server 2017 Always On可用性组实现读写分离：
- **服务器A（主节点）**：处理所有写操作和常规读操作
- **服务器B（副节点）**：专门处理数据采集等读操作，分担主节点压力

### 1.2 可行性分析
✅ **完全可行**，该方案具有以下优势：
- **读写分离**：数据采集连接副节点，不影响主节点性能
- **高可用性**：主节点故障时可快速切换到副节点
- **数据一致性**：Always On保证数据实时同步
- **负载均衡**：分散数据库访问压力

### 1.3 注意事项
⚠️ **重要提醒**：
- 副节点数据有轻微延迟（通常毫秒级），数据采集场景可接受
- 只有同步到副节点的数据库才能被读取
- 需要使用**只读路由**或**指定ApplicationIntent=ReadOnly**连接副节点

---

## 二、环境准备

### 2.1 服务器信息
| 服务器 | IP地址 | 主机名 | 角色 | 端口 |
|--------|--------|--------|------|------|
| 服务器A | 192.168.1.10 | sql-primary | 主副本 | 1433 |
| 服务器B | 192.168.1.11 | sql-secondary | 辅助副本 | 1433 |

> 📝 请根据实际环境修改IP地址和主机名

### 2.2 前置条件
- ✅ 两台服务器均已安装Docker
- ✅ 服务器间网络互通，防火墙开放1433和5022端口
- ✅ Docker版本建议18.09+

### 2.3 端口规划
```bash
# 需要开放的端口
1433    # SQL Server数据库端口
5022    # Always On端点通信端口
```

---

## 三、部署步骤

### 3.1 在两台服务器上部署SQL Server 2017容器

#### 服务器A（主节点）部署
```bash
# 创建数据持久化目录
mkdir -p /data/sqlserver/data
mkdir -p /data/sqlserver/log
mkdir -p /data/sqlserver/backup

# 启动SQL Server 2017容器
docker run -e "ACCEPT_EULA=Y" \
  -e "SA_PASSWORD=YourStrong@Passw0rd" \
  -e "MSSQL_PID=Standard" \
  -e "MSSQL_AGENT_ENABLED=true" \
  -p 1433:1433 \
  -v /data/sqlserver/data:/var/opt/mssql/data \
  -v /data/sqlserver/log:/var/opt/mssql/log \
  -v /data/sqlserver/backup:/var/opt/mssql/backup \
  --name sql-primary \
  --hostname sql-primary \
  --restart always \
  -d mcr.microsoft.com/mssql/server:2017-latest

# 检查容器状态
docker ps | grep sql-primary
docker logs sql-primary
```

#### 服务器B（副节点）部署
```bash
# 创建数据持久化目录
mkdir -p /data/sqlserver/data
mkdir -p /data/sqlserver/log
mkdir -p /data/sqlserver/backup

# 启动SQL Server 2017容器
docker run -e "ACCEPT_EULA=Y" \
  -e "SA_PASSWORD=YourStrong@Passw0rd" \
  -e "MSSQL_PID=Standard" \
  -e "MSSQL_AGENT_ENABLED=true" \
  -p 1433:1433 \
  -v /data/sqlserver/data:/var/opt/mssql/data \
  -v /data/sqlserver/log:/var/opt/mssql/log \
  -v /data/sqlserver/backup:/var/opt/mssql/backup \
  --name sql-secondary \
  --hostname sql-secondary \
  --restart always \
  -d mcr.microsoft.com/mssql/server:2017-latest

# 检查容器状态
docker ps | grep sql-secondary
docker logs sql-secondary
```

> ⚠️ **安全提醒**：请修改`SA_PASSWORD`为强密码，密码要求：
> - 至少8个字符
> - 包含大写字母、小写字母、数字和特殊字符

---

### 3.2 配置Always On可用性组

#### 3.2.1 在主节点（服务器A）配置

**步骤1：启用Always On功能**
```sql
-- 进入容器
docker exec -it sql-primary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd'

-- 启用Always On
:setvar HADRON_ENABLED 1
GO

-- 退出后重启容器
docker restart sql-primary
```

**步骤2：创建数据库迁移镜像端点**
```sql
-- 重新连接
docker exec -it sql-primary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd'

-- 创建数据库主密钥
USE master;
GO
CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'YourStrong@Passw0rd';
GO

-- 创建证书
CREATE CERTIFICATE dbm_certificate 
    WITH SUBJECT = 'dbm certificate for primary';
GO

-- 备份证书（用于副节点）
BACKUP CERTIFICATE dbm_certificate
    TO FILE = '/var/opt/mssql/backup/dbm_certificate.cer'
    WITH PRIVATE KEY (
        FILE = '/var/opt/mssql/backup/dbm_certificate.pvk',
        ENCRYPTION BY PASSWORD = 'YourStrong@Passw0rd'
    );
GO

-- 创建镜像端点
CREATE ENDPOINT [Hadr_endpoint]
    STATE = STARTED
    AS TCP (LISTENER_PORT = 5022, LISTENER_IP = ALL)
    FOR DATA_MIRRORING (
        ROLE = ALL,
        AUTHENTICATION = CERTIFICATE dbm_certificate,
        ENCRYPTION = REQUIRED ALGORITHM AES
    );
GO
```

**步骤3：将证书复制到服务器B**
```bash
# 在服务器A上执行
docker cp sql-primary:/var/opt/mssql/backup/dbm_certificate.cer /tmp/
docker cp sql-primary:/var/opt/mssql/backup/dbm_certificate.pvk /tmp/

# 通过scp或其他方式传输到服务器B
scp /tmp/dbm_certificate.cer root@192.168.1.11:/tmp/
scp /tmp/dbm_certificate.pvk root@192.168.1.11:/tmp/
```

#### 3.2.2 在副节点（服务器B）配置

**步骤1：启用Always On功能**
```sql
-- 进入容器
docker exec -it sql-secondary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd'

-- 重启容器启用Always On
docker restart sql-secondary
```

**步骤2：导入证书并创建端点**
```bash
# 将证书复制到容器内
docker cp /tmp/dbm_certificate.cer sql-secondary:/var/opt/mssql/backup/
docker cp /tmp/dbm_certificate.pvk sql-secondary:/var/opt/mssql/backup/

# 连接SQL Server
docker exec -it sql-secondary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd'
```

```sql
-- 创建数据库主密钥
USE master;
GO
CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'YourStrong@Passw0rd';
GO

-- 导入证书
CREATE CERTIFICATE dbm_certificate
    FROM FILE = '/var/opt/mssql/backup/dbm_certificate.cer'
    WITH PRIVATE KEY (
        FILE = '/var/opt/mssql/backup/dbm_certificate.pvk',
        DECRYPTION BY PASSWORD = 'YourStrong@Passw0rd'
    );
GO

-- 创建镜像端点
CREATE ENDPOINT [Hadr_endpoint]
    STATE = STARTED
    AS TCP (LISTENER_PORT = 5022, LISTENER_IP = ALL)
    FOR DATA_MIRRORING (
        ROLE = ALL,
        AUTHENTICATION = CERTIFICATE dbm_certificate,
        ENCRYPTION = REQUIRED ALGORITHM AES
    );
GO
```

#### 3.2.3 创建可用性组

**在主节点（服务器A）执行：**

```sql
-- 连接主节点
docker exec -it sql-primary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd'

-- 创建可用性组
CREATE AVAILABILITY GROUP [AG_ReadScale]
    WITH (
        AUTOMATED_BACKUP_PREFERENCE = PRIMARY,
        DB_FAILOVER = OFF,
        DTC_SUPPORT = NONE,
        CLUSTER_TYPE = NONE
    )
    FOR REPLICA ON
        N'sql-primary' WITH (
            ENDPOINT_URL = N'tcp://192.168.1.10:5022',
            AVAILABILITY_MODE = ASYNCHRONOUS_COMMIT,
            SEEDING_MODE = AUTOMATIC,
            FAILOVER_MODE = MANUAL,
            SECONDARY_ROLE (ALLOW_CONNECTIONS = NO)
        ),
        N'sql-secondary' WITH (
            ENDPOINT_URL = N'tcp://192.168.1.11:5022',
            AVAILABILITY_MODE = ASYNCHRONOUS_COMMIT,
            SEEDING_MODE = AUTOMATIC,
            FAILOVER_MODE = MANUAL,
            SECONDARY_ROLE (ALLOW_CONNECTIONS = READ_ONLY)  -- 关键：允许副本只读
        );
GO
```

> 📌 **配置说明**：
> - `CLUSTER_TYPE = NONE`：无需Windows集群，适合Docker环境
> - `ASYNCHRONOUS_COMMIT`：异步提交，性能更好，适合读写分离场景
> - `SECONDARY_ROLE (ALLOW_CONNECTIONS = READ_ONLY)`：副节点允许只读连接

**在副节点（服务器B）执行：**

```sql
-- 连接副节点
docker exec -it sql-secondary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd'

-- 加入可用性组
ALTER AVAILABILITY GROUP [AG_ReadScale] JOIN;
GO

-- 允许自动种子化
ALTER AVAILABILITY GROUP [AG_ReadScale] GRANT CREATE ANY DATABASE;
GO
```

---

### 3.3 添加数据库到可用性组

**在主节点（服务器A）执行：**

```sql
-- 创建测试数据库
CREATE DATABASE TestDB;
GO

-- 设置数据库为完整恢复模式（必需）
ALTER DATABASE TestDB SET RECOVERY FULL;
GO

-- 执行完整备份（激活日志链）
BACKUP DATABASE TestDB TO DISK = '/var/opt/mssql/backup/TestDB.bak';
GO

-- 将数据库添加到可用性组
ALTER AVAILABILITY GROUP [AG_ReadScale] ADD DATABASE TestDB;
GO
```

**验证同步状态：**
```sql
-- 在主节点查看同步状态
SELECT 
    ag.name AS AvailabilityGroup,
    ar.replica_server_name AS ReplicaServer,
    drs.database_name AS DatabaseName,
    drs.synchronization_state_desc AS SyncState,
    drs.synchronization_health_desc AS SyncHealth
FROM sys.dm_hadr_database_replica_states drs
JOIN sys.availability_replicas ar ON drs.replica_id = ar.replica_id
JOIN sys.availability_groups ag ON ar.group_id = ag.group_id
ORDER BY ag.name, ar.replica_server_name;
GO
```

---

## 四、读写分离连接配置

### 4.1 主节点连接（读写操作）

**连接字符串：**
```
Server=192.168.1.10,1433;Database=TestDB;User Id=sa;Password=YourStrong@Passw0rd;
```

**应用场景：**
- 业务系统的正常读写操作
- 数据更新、插入、删除操作
- 事务性操作

### 4.2 副节点连接（只读操作）

**方式1：直连副节点（推荐用于数据采集）**
```
Server=192.168.1.11,1433;Database=TestDB;User Id=sa;Password=YourStrong@Passw0rd;ApplicationIntent=ReadOnly;
```

**方式2：使用可用性组监听器**
```
Server=AG_ReadScale;Database=TestDB;User Id=sa;Password=YourStrong@Passw0rd;ApplicationIntent=ReadOnly;
```

> 📌 **关键参数**：`ApplicationIntent=ReadOnly` 强制连接到可读副本

**应用场景：**
- ✅ 数据采集程序（你的主要需求）
- ✅ 报表查询
- ✅ 数据分析
- ✅ 备份任务

### 4.3 各语言连接示例

#### Python连接示例
```python
import pyodbc

# 主节点连接（读写）
conn_primary = pyodbc.connect(
    'DRIVER={ODBC Driver 17 for SQL Server};'
    'SERVER=192.168.1.10,1433;'
    'DATABASE=TestDB;'
    'UID=sa;'
    'PWD=YourStrong@Passw0rd'
)

# 副节点连接（只读 - 数据采集使用）
conn_secondary = pyodbc.connect(
    'DRIVER={ODBC Driver 17 for SQL Server};'
    'SERVER=192.168.1.11,1433;'
    'DATABASE=TestDB;'
    'UID=sa;'
    'PWD=YourStrong@Passw0rd;'
    'ApplicationIntent=ReadOnly'
)

# 数据采集示例
cursor = conn_secondary.cursor()
cursor.execute("SELECT * FROM SensorData WHERE timestamp > ?", last_collect_time)
data = cursor.fetchall()
```

#### C#连接示例
```csharp
using System.Data.SqlClient;

// 主节点连接（读写）
string connStrPrimary = "Server=192.168.1.10,1433;Database=TestDB;User Id=sa;Password=YourStrong@Passw0rd;";
SqlConnection connPrimary = new SqlConnection(connStrPrimary);

// 副节点连接（只读 - 数据采集使用）
string connStrSecondary = "Server=192.168.1.11,1433;Database=TestDB;User Id=sa;Password=YourStrong@Passw0rd;ApplicationIntent=ReadOnly;";
SqlConnection connSecondary = new SqlConnection(connStrSecondary);

// 数据采集示例
using (connSecondary)
{
    connSecondary.Open();
    SqlCommand cmd = new SqlCommand("SELECT * FROM SensorData WHERE timestamp > @lastTime", connSecondary);
    cmd.Parameters.AddWithValue("@lastTime", lastCollectTime);
    SqlDataReader reader = cmd.ExecuteReader();
    // 处理数据...
}
```

#### Java连接示例
```java
import java.sql.*;

// 主节点连接（读写）
String urlPrimary = "jdbc:sqlserver://192.168.1.10:1433;databaseName=TestDB;user=sa;password=YourStrong@Passw0rd";
Connection connPrimary = DriverManager.getConnection(urlPrimary);

// 副节点连接（只读 - 数据采集使用）
String urlSecondary = "jdbc:sqlserver://192.168.1.11:1433;databaseName=TestDB;user=sa;password=YourStrong@Passw0rd;applicationIntent=ReadOnly";
Connection connSecondary = DriverManager.getConnection(urlSecondary);

// 数据采集示例
PreparedStatement stmt = connSecondary.prepareStatement(
    "SELECT * FROM SensorData WHERE timestamp > ?"
);
stmt.setTimestamp(1, lastCollectTime);
ResultSet rs = stmt.executeQuery();
```

---

## 五、监控与维护

### 5.1 查看可用性组状态

```sql
-- 查看可用性组整体状态
SELECT 
    ag.name AS AG_Name,
    ar.replica_server_name AS Replica,
    ar.availability_mode_desc AS AvailabilityMode,
    ars.role_desc AS Role,
    ars.operational_state_desc AS OperationalState,
    ars.connected_state_desc AS ConnectedState,
    ars.synchronization_health_desc AS SyncHealth
FROM sys.availability_groups ag
JOIN sys.availability_replicas ar ON ag.group_id = ar.group_id
JOIN sys.dm_hadr_availability_replica_states ars ON ar.replica_id = ars.replica_id;
GO
```

### 5.2 查看数据库同步状态

```sql
-- 查看数据库同步延迟
SELECT 
    ar.replica_server_name AS Replica,
    db_name(drs.database_id) AS DatabaseName,
    drs.synchronization_state_desc AS SyncState,
    drs.synchronization_health_desc AS SyncHealth,
    drs.log_send_queue_size AS LogSendQueueKB,
    drs.redo_queue_size AS RedoQueueKB,
    drs.last_commit_time AS LastCommitTime
FROM sys.dm_hadr_database_replica_states drs
JOIN sys.availability_replicas ar ON drs.replica_id = ar.replica_id
ORDER BY ar.replica_server_name;
GO
```

### 5.3 监控副节点读取性能

```sql
-- 查看副节点上的活动连接
SELECT 
    session_id,
    login_name,
    host_name,
    program_name,
    last_request_start_time,
    reads,
    logical_reads
FROM sys.dm_exec_sessions
WHERE is_user_process = 1
ORDER BY last_request_start_time DESC;
GO
```

### 5.4 自动化监控脚本

创建监控脚本 `monitor-ag.sh`：

```bash
#!/bin/bash

echo "=== SQL Server 可用性组状态监控 ==="
echo "检查时间: $(date)"
echo ""

# 检查主节点
echo ">>> 主节点状态 (服务器A)"
docker exec sql-primary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd' -Q "
SELECT 
    ar.replica_server_name AS Replica,
    ars.role_desc AS Role,
    ars.connected_state_desc AS ConnectedState,
    ars.synchronization_health_desc AS SyncHealth
FROM sys.availability_replicas ar
JOIN sys.dm_hadr_availability_replica_states ars ON ar.replica_id = ars.replica_id;
" -h-1 -W

echo ""
echo ">>> 副节点状态 (服务器B)"
docker exec sql-secondary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd' -Q "
SELECT 
    db_name(drs.database_id) AS DatabaseName,
    drs.synchronization_state_desc AS SyncState,
    drs.log_send_queue_size AS LogSendQueueKB,
    drs.redo_queue_size AS RedoQueueKB
FROM sys.dm_hadr_database_replica_states drs;
" -h-1 -W

echo ""
echo "=== 监控完成 ==="
```

设置定时监控：
```bash
# 添加到crontab，每5分钟检查一次
crontab -e
*/5 * * * * /path/to/monitor-ag.sh >> /var/log/ag-monitor.log 2>&1
```

---

## 六、故障转移与恢复

### 6.1 手动故障转移

**场景**：主节点维护，需要切换到副节点

```sql
-- 在副节点执行
ALTER AVAILABILITY GROUP [AG_ReadScale] FAILOVER;
GO
```

### 6.2 故障转移后的操作

```sql
-- 检查新的主副本角色
SELECT 
    ar.replica_server_name,
    ars.role_desc
FROM sys.availability_replicas ar
JOIN sys.dm_hadr_availability_replica_states ars ON ar.replica_id = ars.replica_id;
GO

-- 更新应用连接配置，指向新的主节点
```

### 6.3 恢复原始配置

```sql
-- 原主节点恢复后，再次故障转移回去
-- 在原主节点（服务器A）执行
ALTER AVAILABILITY GROUP [AG_ReadScale] FAILOVER;
GO
```

---

## 七、性能优化建议

### 7.1 副节点优化

```sql
-- 在副节点启用读取意向锁优化
-- 连接到副节点执行
ALTER DATABASE TestDB SET READ_COMMITTED_SNAPSHOT ON;
GO
```

### 7.2 索引优化

```sql
-- 在主节点创建索引，自动同步到副节点
-- 针对数据采集查询创建索引
CREATE NONCLUSTERED INDEX IX_SensorData_Timestamp 
ON SensorData(timestamp) 
INCLUDE (sensor_id, value);
GO
```

### 7.3 统计信息更新

```sql
-- 定期更新统计信息（在主节点执行，自动同步）
UPDATE STATISTICS SensorData WITH FULLSCAN;
GO
```

---

## 八、常见问题排查

### 8.1 副节点无法连接

**检查端点状态：**
```sql
SELECT 
    name,
    type_desc,
    state_desc,
    port
FROM sys.tcp_endpoints
WHERE type_desc = 'DATABASE_MIRRORING';
GO
```

**检查防火墙：**
```bash
# 开放5022端口
firewall-cmd --permanent --add-port=5022/tcp
firewall-cmd --reload
```

### 8.2 数据同步延迟

**检查网络延迟：**
```bash
# 在服务器A执行
ping 192.168.1.11

# 检查网络带宽
iperf3 -s  # 在服务器B执行
iperf3 -c 192.168.1.11  # 在服务器A执行
```

**检查日志队列：**
```sql
SELECT 
    replica_server_name,
    database_name,
    log_send_queue_size,
    redo_queue_size
FROM sys.dm_hadr_database_replica_states drs
JOIN sys.availability_replicas ar ON drs.replica_id = ar.replica_id;
GO
```

### 8.3 副节点只读错误

**错误信息：**
```
数据库 "TestDB" 是可用性副本，并且为只读访问而打开。
不允许对数据进行更新。
```

**解决方案：**
- ✅ 这是正常行为，副节点只能读取
- ✅ 确保数据采集程序只执行SELECT查询
- ✅ 所有写操作必须连接到主节点

---

## 九、备份策略

### 9.1 在主节点执行备份

```sql
-- 完整备份
BACKUP DATABASE TestDB 
TO DISK = '/var/opt/mssql/backup/TestDB_Full.bak'
WITH COMPRESSION;
GO

-- 差异备份
BACKUP DATABASE TestDB 
TO DISK = '/var/opt/mssql/backup/TestDB_Diff.bak'
WITH DIFFERENTIAL, COMPRESSION;
GO

-- 事务日志备份
BACKUP LOG TestDB 
TO DISK = '/var/opt/mssql/backup/TestDB_Log.trn'
WITH COMPRESSION;
GO
```

### 9.2 自动备份脚本

```bash
#!/bin/bash
# backup-db.sh

BACKUP_DIR="/data/sqlserver/backup"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

docker exec sql-primary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd' -Q "
BACKUP DATABASE TestDB 
TO DISK = '/var/opt/mssql/backup/TestDB_Full_${TIMESTAMP}.bak'
WITH COMPRESSION;
"

# 删除7天前的备份
find $BACKUP_DIR -name "TestDB_Full_*.bak" -mtime +7 -delete

echo "备份完成: TestDB_Full_${TIMESTAMP}.bak"
```

设置定时备份：
```bash
crontab -e
# 每天凌晨2点执行完整备份
0 2 * * * /path/to/backup-db.sh
```

---

## 十、应用实施建议

### 10.1 数据采集程序配置

**配置文件示例（config.ini）：**
```ini
[database]
# 主节点连接（用于写操作，如保存采集日志）
primary_host = 192.168.1.10
primary_port = 1433
primary_database = TestDB

# 副节点连接（用于数据采集读取）
secondary_host = 192.168.1.11
secondary_port = 1433
secondary_database = TestDB

# 通用配置
username = sa
password = YourStrong@Passw0rd
connection_timeout = 30
```

**采集程序逻辑：**
```python
class DataCollector:
    def __init__(self):
        # 初始化两个连接池
        self.read_conn = self._create_connection(use_secondary=True)
        self.write_conn = self._create_connection(use_secondary=False)
    
    def _create_connection(self, use_secondary=False):
        if use_secondary:
            # 连接副节点（只读）
            conn_str = (
                f'DRIVER={{ODBC Driver 17 for SQL Server}};'
                f'SERVER={config.secondary_host},{config.secondary_port};'
                f'DATABASE={config.secondary_database};'
                f'UID={config.username};'
                f'PWD={config.password};'
                f'ApplicationIntent=ReadOnly'
            )
        else:
            # 连接主节点（读写）
            conn_str = (
                f'DRIVER={{ODBC Driver 17 for SQL Server}};'
                f'SERVER={config.primary_host},{config.primary_port};'
                f'DATABASE={config.primary_database};'
                f'UID={config.username};'
                f'PWD={config.password}'
            )
        return pyodbc.connect(conn_str)
    
    def collect_data(self):
        """从副节点读取需要采集的数据"""
        cursor = self.read_conn.cursor()
        cursor.execute("""
            SELECT device_id, sensor_type, target_value 
            FROM CollectionConfig 
            WHERE is_enabled = 1
        """)
        return cursor.fetchall()
    
    def save_result(self, data):
        """采集结果写入主节点"""
        cursor = self.write_conn.cursor()
        cursor.execute("""
            INSERT INTO CollectionResults (device_id, value, timestamp)
            VALUES (?, ?, GETDATE())
        """, data['device_id'], data['value'])
        self.write_conn.commit()
```

### 10.2 连接重试机制

```python
import time
from functools import wraps

def retry_on_failure(max_retries=3, delay=5):
    def decorator(func):
        @wraps(func)
        def wrapper(*args, **kwargs):
            for attempt in range(max_retries):
                try:
                    return func(*args, **kwargs)
                except Exception as e:
                    if attempt < max_retries - 1:
                        print(f"连接失败，{delay}秒后重试... (尝试 {attempt+1}/{max_retries})")
                        time.sleep(delay)
                    else:
                        print(f"达到最大重试次数，操作失败: {e}")
                        raise
        return wrapper
    return decorator

@retry_on_failure(max_retries=3, delay=5)
def execute_query(connection, query):
    cursor = connection.cursor()
    cursor.execute(query)
    return cursor.fetchall()
```

---

## 十一、总结

### 11.1 方案优势
✅ **读写分离**：数据采集不影响主节点性能  
✅ **高可用性**：主节点故障可快速切换  
✅ **易于扩展**：可添加更多副节点分担读取压力  
✅ **Docker部署**：环境一致，易于迁移和管理  
✅ **成本优化**：充分利用硬件资源  

### 11.2 注意事项
⚠️ **同步延迟**：副节点数据有毫秒级延迟（通常<100ms）  
⚠️ **只读限制**：副节点不能执行写操作  
⚠️ **证书管理**：妥善保管证书文件，避免泄露  
⚠️ **监控告警**：及时发现同步异常  

### 11.3 适用场景
✅ 数据采集系统（你的主要需求）  
✅ 报表查询系统  
✅ 数据分析平台  
✅ 读多写少的业务场景  

---

## 十二、快速部署检查清单

- [ ] 两台服务器Docker环境正常
- [ ] 网络互通，防火墙开放1433和5022端口
- [ ] 服务器A部署SQL Server容器
- [ ] 服务器B部署SQL Server容器
- [ ] 主节点启用Always On并创建证书
- [ ] 证书复制到副节点
- [ ] 副节点导入证书并创建端点
- [ ] 创建可用性组（主节点）
- [ ] 副节点加入可用性组
- [ ] 创建数据库并添加到可用性组
- [ ] 验证同步状态
- [ ] 配置应用连接字符串
- [ ] 测试读写分离功能
- [ ] 配置监控和备份

---

## 附录：快速命令参考

### 容器管理
```bash
# 查看容器状态
docker ps -a | grep sql

# 查看容器日志
docker logs sql-primary
docker logs sql-secondary

# 进入容器
docker exec -it sql-primary bash

# 重启容器
docker restart sql-primary
```

### SQL Server连接
```bash
# 使用sqlcmd连接
docker exec -it sql-primary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'YourStrong@Passw0rd'
```

### 快速诊断
```sql
-- 查看所有可用性组
SELECT * FROM sys.availability_groups;

-- 查看副本状态
SELECT * FROM sys.dm_hadr_availability_replica_states;

-- 查看数据库同步状态
SELECT * FROM sys.dm_hadr_database_replica_states;
```

---

**文档版本：** v1.0  
**最后更新：** 2025年11月3日  
**适用环境：** Docker + SQL Server 2017  
**支持系统：** Linux (Ubuntu/CentOS/RHEL)  

如有问题，请参考官方文档：
- [SQL Server Always On 可用性组](https://docs.microsoft.com/sql/database-engine/availability-groups/windows/overview-of-always-on-availability-groups-sql-server)
- [SQL Server on Docker](https://docs.microsoft.com/sql/linux/quickstart-install-connect-docker)
