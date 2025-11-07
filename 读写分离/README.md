# SQL Server 读写分离部署方案

## 📋 方案概述

本方案实现基于Docker的SQL Server 2017读写分离架构，通过Always On可用性组实现：
- **服务器A（主节点）**：处理所有写操作和常规读操作
- **服务器B（副节点）**：专门处理数据采集等读操作

## ✅ 可行性说明

**完全可行！** 这是SQL Server推荐的读写分离实现方案，具有以下优势：

### 优势
1. ✅ **性能优化**：数据采集连接副节点，不影响主节点性能
2. ✅ **高可用性**：主节点故障时可快速切换
3. ✅ **数据一致性**：Always On实时同步数据
4. ✅ **负载均衡**：合理分散数据库访问压力
5. ✅ **扩展性强**：可添加更多副节点

### 注意事项
- ⚠️ 副节点数据有轻微延迟（通常毫秒级）
- ⚠️ 副节点只能执行读操作
- ⚠️ 需要Enterprise或Standard版本支持Always On

## 📁 文件说明

### 1. 部署文档
**文件名：** `Docker环境SQL Server 2017读写分离部署指南.md`

**内容：**
- 详细的架构说明
- 分步部署指南
- 连接配置示例
- 监控与维护方法
- 故障排查步骤
- 性能优化建议

**适用对象：** 运维人员、DBA、系统管理员

### 2. 自动化部署脚本
**文件名：** `deploy-read-write-separation.sh`

**功能：**
- 自动检测服务器角色
- 一键部署SQL Server容器
- 自动配置Always On可用性组
- 创建测试数据库
- 生成监控脚本

**使用方法：**
```bash
# 1. 修改脚本中的配置参数
vim deploy-read-write-separation.sh

# 2. 在主节点服务器执行
chmod +x deploy-read-write-separation.sh
./deploy-read-write-separation.sh

# 3. 在副节点服务器执行
chmod +x deploy-read-write-separation.sh
./deploy-read-write-separation.sh
```

### 3. 数据采集示例程序
**文件名：** `data_collector_example.py`

**功能：**
- 演示如何使用读写分离
- 从副节点读取采集配置
- 将采集结果写入主节点
- 包含重连机制和错误处理
- 支持历史数据查询

**依赖安装：**
```bash
pip install pyodbc sqlalchemy pandas
```

**运行方法：**
```bash
# 1. 修改数据库连接配置
vim data_collector_example.py

# 2. 运行程序
python data_collector_example.py
```

## 🚀 快速开始

### 第一步：准备环境
1. 确保两台服务器已安装Docker
2. 确保服务器间网络互通
3. 开放端口：1433（SQL Server）、5022（Always On）

### 第二步：部署主节点
```bash
# 在服务器A执行
./deploy-read-write-separation.sh
```

### 第三步：部署副节点
```bash
# 在服务器B执行
./deploy-read-write-separation.sh
```

### 第四步：验证部署
```bash
# 运行监控脚本
/usr/local/bin/monitor-ag.sh
```

### 第五步：配置应用程序
```python
# 主节点连接（写操作）
conn_primary = "Server=192.168.1.10,1433;Database=TestDB;User Id=sa;Password=YourPass;"

# 副节点连接（读操作 - 数据采集）
conn_secondary = "Server=192.168.1.11,1433;Database=TestDB;User Id=sa;Password=YourPass;ApplicationIntent=ReadOnly;"
```

## 📊 架构图

```
┌─────────────────────────────────────────────────────────────┐
│                     应用程序层                                │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  ┌──────────────────┐              ┌──────────────────┐    │
│  │  业务系统         │              │  数据采集程序     │    │
│  │  (读写操作)       │              │  (只读操作)       │    │
│  └────────┬─────────┘              └─────────┬────────┘    │
│           │                                   │              │
└───────────┼───────────────────────────────────┼─────────────┘
            │                                   │
            │ 连接                               │ 连接
            │ (读写)                             │ (只读)
            ▼                                   ▼
┌───────────────────────┐      同步      ┌──────────────────────┐
│   服务器A (主节点)     │◄──────────────►│   服务器B (副节点)    │
│                       │  Always On     │                      │
│  ┌─────────────────┐ │   5022端口     │ ┌─────────────────┐  │
│  │ SQL Server 2017 │ │                │ │ SQL Server 2017 │  │
│  │    (读写)       │ │                │ │    (只读)       │  │
│  └─────────────────┘ │                │ └─────────────────┘  │
│                       │                │                      │
│  IP: 192.168.1.10    │                │  IP: 192.168.1.11   │
│  端口: 1433           │                │  端口: 1433          │
└───────────────────────┘                └──────────────────────┘
```

## 🔌 连接配置

### Python连接示例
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

# 副节点连接（只读 - 数据采集）
conn_secondary = pyodbc.connect(
    'DRIVER={ODBC Driver 17 for SQL Server};'
    'SERVER=192.168.1.11,1433;'
    'DATABASE=TestDB;'
    'UID=sa;'
    'PWD=YourStrong@Passw0rd;'
    'ApplicationIntent=ReadOnly'  # 关键参数
)
```

### C#连接示例
```csharp
// 主节点连接（读写）
string connStrPrimary = "Server=192.168.1.10,1433;Database=TestDB;User Id=sa;Password=YourStrong@Passw0rd;";

// 副节点连接（只读）
string connStrSecondary = "Server=192.168.1.11,1433;Database=TestDB;User Id=sa;Password=YourStrong@Passw0rd;ApplicationIntent=ReadOnly;";
```

### Java连接示例
```java
// 主节点连接（读写）
String urlPrimary = "jdbc:sqlserver://192.168.1.10:1433;databaseName=TestDB;user=sa;password=YourStrong@Passw0rd";

// 副节点连接（只读）
String urlSecondary = "jdbc:sqlserver://192.168.1.11:1433;databaseName=TestDB;user=sa;password=YourStrong@Passw0rd;applicationIntent=ReadOnly";
```

## 📈 监控与维护

### 查看可用性组状态
```sql
SELECT 
    ag.name AS AvailabilityGroup,
    ar.replica_server_name AS Replica,
    ars.role_desc AS Role,
    ars.connected_state_desc AS Connected,
    ars.synchronization_health_desc AS SyncHealth
FROM sys.availability_groups ag
JOIN sys.availability_replicas ar ON ag.group_id = ar.group_id
JOIN sys.dm_hadr_availability_replica_states ars ON ar.replica_id = ars.replica_id;
```

### 查看同步延迟
```sql
SELECT 
    ar.replica_server_name AS Replica,
    db_name(drs.database_id) AS DatabaseName,
    drs.synchronization_state_desc AS SyncState,
    drs.log_send_queue_size AS LogQueueKB,
    drs.redo_queue_size AS RedoQueueKB
FROM sys.dm_hadr_database_replica_states drs
JOIN sys.availability_replicas ar ON drs.replica_id = ar.replica_id;
```

### 自动监控
```bash
# 运行监控脚本
/usr/local/bin/monitor-ag.sh

# 设置定时监控（每5分钟）
crontab -e
*/5 * * * * /usr/local/bin/monitor-ag.sh >> /var/log/ag-monitor.log 2>&1
```

## 🔧 故障处理

### 主节点故障切换
```sql
-- 在副节点执行
ALTER AVAILABILITY GROUP [AG_ReadScale] FAILOVER;
```

### 恢复原始配置
```sql
-- 在原主节点执行
ALTER AVAILABILITY GROUP [AG_ReadScale] FAILOVER;
```

### 常见问题

#### 问题1：副节点无法连接
**解决方案：**
1. 检查防火墙：`firewall-cmd --list-ports`
2. 检查端点状态：`SELECT * FROM sys.tcp_endpoints`
3. 验证证书：`SELECT * FROM sys.certificates`

#### 问题2：同步延迟过大
**解决方案：**
1. 检查网络带宽：`iperf3`
2. 检查磁盘性能：`iostat`
3. 优化日志大小：增加日志文件大小

#### 问题3：副节点只读错误
**正常现象！** 副节点只能执行SELECT查询，所有写操作必须连接主节点。

## 💡 最佳实践

### 1. 应用程序设计
- ✅ 明确区分读写操作
- ✅ 数据采集连接副节点
- ✅ 写操作连接主节点
- ✅ 实现连接重试机制

### 2. 数据库设计
- ✅ 创建合适的索引
- ✅ 定期更新统计信息
- ✅ 分区大表提高性能

### 3. 运维管理
- ✅ 定期监控同步状态
- ✅ 配置告警通知
- ✅ 定期备份数据库
- ✅ 测试故障转移流程

### 4. 安全配置
- ✅ 使用强密码
- ✅ 限制SA账户使用
- ✅ 创建专用采集账户
- ✅ 启用SSL加密连接

## 📞 技术支持

### 官方文档
- [SQL Server Always On](https://docs.microsoft.com/sql/database-engine/availability-groups/windows/overview-of-always-on-availability-groups-sql-server)
- [SQL Server on Docker](https://docs.microsoft.com/sql/linux/quickstart-install-connect-docker)
- [Read-Scale Out](https://docs.microsoft.com/sql/database-engine/availability-groups/windows/active-secondaries-readable-secondary-replicas-always-on-availability-groups)

### 常用命令参考
```bash
# Docker容器管理
docker ps -a                           # 查看所有容器
docker logs sql-primary                # 查看日志
docker restart sql-primary             # 重启容器
docker exec -it sql-primary bash       # 进入容器

# SQL Server连接
docker exec -it sql-primary /opt/mssql-tools/bin/sqlcmd -S localhost -U sa -P 'Password'

# 系统监控
top                                    # CPU和内存
iostat -x 1                           # 磁盘IO
netstat -antp                         # 网络连接
```

## 📋 检查清单

部署前检查：
- [ ] 两台服务器Docker正常运行
- [ ] 网络互通（ping测试）
- [ ] 防火墙开放端口（1433, 5022）
- [ ] 足够的磁盘空间（建议>100GB）

部署后验证：
- [ ] 容器状态正常
- [ ] 可用性组创建成功
- [ ] 数据库同步正常
- [ ] 主节点可读写
- [ ] 副节点可读取
- [ ] 监控脚本正常运行

应用配置：
- [ ] 修改数据采集程序连接字符串
- [ ] 测试读写分离功能
- [ ] 配置连接重试机制
- [ ] 设置日志记录

## 🎯 总结

本方案通过Docker容器和SQL Server Always On可用性组，实现了高效的读写分离架构：

1. **数据采集程序**连接**副节点**（服务器B），不影响主业务
2. **业务系统**连接**主节点**（服务器A），保证写入性能
3. **自动同步**确保数据一致性
4. **高可用性**保证系统稳定运行

这是一个**成熟、可靠、高效**的解决方案，完全满足你的需求！

---

**版本：** v1.0  
**日期：** 2025年11月3日  
**适用：** Docker + SQL Server 2017  
**系统：** Linux (Ubuntu/CentOS/RHEL)
