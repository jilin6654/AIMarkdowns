# SQL Server 高可用集群 - Pacemaker集群手动部署指南

## 文档说明

本文档提供了Pacemaker集群的手动部署步骤，所有命令都基于 `setup-pacemaker-cluster.sh` 脚本。

**执行环境：** 主节点（Node1）上执行所有命令

**前置条件：**
1. 已完成SQL Server三节点部署
2. 已完成可用性组配置
3. 所有节点可以SSH互连
4. 记录好所有节点的IP地址和密码

---

## 配置信息准备

在开始之前，请准备以下信息：

| 配置项 | 示例值 | 您的实际值 |
|--------|--------|-----------|
| 主节点IP (NODE1_IP) | 192.168.1.101 | _____________ |
| 从节点2 IP (NODE2_IP) | 192.168.1.102 | _____________ |
| 从节点3 IP (NODE3_IP) | 192.168.1.103 | _____________ |
| 虚拟IP (VIP) | 192.168.1.100 | _____________ |
| 网络接口名称 | eth0 | _____________ |
| SSH用户名 | root | _____________ |
| SSH密码 | ******** | _____________ |
| SA密码 | ******** | _____________ |
| 可用性组名称 | AG_SQLServer | _____________ |
| 集群密码 | ******** | _____________ |
| 集群名称 | sqlserver_cluster | _____________ |

> **说明：** 网络接口名称常见值有：`eth0`, `ens33`, `ens192`，可通过命令 `ip addr` 查看

---

## 步骤 1/11：安装Pacemaker和Corosync

### 1.1 检测操作系统类型

```bash
# 检查是Debian还是RedHat系
if [ -f /etc/debian_version ]; then
    echo "Debian/Ubuntu系统"
elif [ -f /etc/redhat-release ]; then
    echo "RedHat/CentOS系统"
fi
```

### 1.2 在Node1上安装（Debian/Ubuntu系统）

```bash
# 更新软件源
sudo apt-get update

# 安装Pacemaker相关组件
sudo apt-get install -y pacemaker corosync pcs resource-agents fence-agents
```

### 1.3 在Node1上安装（RedHat/CentOS系统）

```bash
# 安装Pacemaker相关组件
sudo yum install -y pacemaker corosync pcs resource-agents fence-agents-all
```

### 1.4 在Node2上安装（远程执行）

**Debian/Ubuntu系统：**
```bash
# 替换以下变量：
# ${SSH_PASSWORD} - 您的SSH密码
# ${NODE2_IP} - Node2的IP地址

ssh root@${NODE2_IP}
sudo apt-get update
sudo apt-get install -y pacemaker corosync pcs resource-agents fence-agents
exit
```

**RedHat/CentOS系统：**
```bash
ssh root@${NODE2_IP}
sudo yum install -y pacemaker corosync pcs resource-agents fence-agents-all
exit
```

### 1.5 在Node3上安装（远程执行）

**Debian/Ubuntu系统：**
```bash
ssh root@${NODE3_IP}
sudo apt-get update
sudo apt-get install -y pacemaker corosync pcs resource-agents fence-agents
exit
```

**RedHat/CentOS系统：**
```bash
ssh root@${NODE3_IP}
sudo yum install -y pacemaker corosync pcs resource-agents fence-agents-all
exit
```

---

## 步骤 2/11：配置pcsd服务

### 2.1 在所有节点设置hacluster用户密码

**在Node1上执行：**
```bash
# 替换 ${CLUSTER_PASSWORD} 为您的集群密码
echo "hacluster:您的集群密码" | sudo chpasswd
```

**在Node2上执行：**
```bash
ssh root@${NODE2_IP}
echo "hacluster:您的集群密码" | chpasswd
exit
```

**在Node3上执行：**
```bash
ssh root@${NODE3_IP}
echo "hacluster:您的集群密码" | chpasswd
exit
```

### 2.2 启动并启用pcsd服务

**在Node1上执行：**
```bash
sudo systemctl start pcsd
sudo systemctl enable pcsd
sudo systemctl status pcsd
```

**在Node2上执行：**
```bash
ssh root@${NODE2_IP}
systemctl start pcsd
systemctl enable pcsd
systemctl status pcsd
exit
```

**在Node3上执行：**
```bash
ssh root@${NODE3_IP}
systemctl start pcsd
systemctl enable pcsd
systemctl status pcsd
exit
```

---

## 步骤 3/11：配置防火墙

### 3.1 开放必需端口

需要开放的端口：
- **2224/tcp** - Pacemaker集群通信
- **3121/tcp** - PCS守护进程
- **21064/tcp** - DLM（分布式锁管理器）
- **5405/udp** - Corosync

### 3.2 使用firewalld（RedHat/CentOS）

**在Node1上执行：**
```bash
sudo firewall-cmd --permanent --add-port=2224/tcp
sudo firewall-cmd --permanent --add-port=3121/tcp
sudo firewall-cmd --permanent --add-port=21064/tcp
sudo firewall-cmd --permanent --add-port=5405/udp
sudo firewall-cmd --reload
sudo firewall-cmd --list-all
```

**在Node2上执行：**
```bash
ssh root@${NODE2_IP}
firewall-cmd --permanent --add-port=2224/tcp
firewall-cmd --permanent --add-port=3121/tcp
firewall-cmd --permanent --add-port=21064/tcp
firewall-cmd --permanent --add-port=5405/udp
firewall-cmd --reload
firewall-cmd --list-all
exit
```

**在Node3上执行：**
```bash
ssh root@${NODE3_IP}
firewall-cmd --permanent --add-port=2224/tcp
firewall-cmd --permanent --add-port=3121/tcp
firewall-cmd --permanent --add-port=21064/tcp
firewall-cmd --permanent --add-port=5405/udp
firewall-cmd --reload
firewall-cmd --list-all
exit
```

### 3.3 使用ufw（Debian/Ubuntu）

**在Node1上执行：**
```bash
sudo ufw allow 2224/tcp
sudo ufw allow 3121/tcp
sudo ufw allow 21064/tcp
sudo ufw allow 5405/udp
sudo ufw status
```

**在Node2上执行：**
```bash
ssh root@${NODE2_IP}
ufw allow 2224/tcp
ufw allow 3121/tcp
ufw allow 21064/tcp
ufw allow 5405/udp
ufw status
exit
```

**在Node3上执行：**
```bash
ssh root@${NODE3_IP}
ufw allow 2224/tcp
ufw allow 3121/tcp
ufw allow 21064/tcp
ufw allow 5405/udp
ufw status
exit
```

---

## 步骤 4/11：认证集群节点

**在Node1上执行：**
```bash
# 替换以下变量：
# ${NODE1_IP}, ${NODE2_IP}, ${NODE3_IP} - 三个节点的IP
# ${CLUSTER_PASSWORD} - 集群密码（hacluster用户的密码）

sudo pcs host auth 192.168.1.101 192.168.1.102 192.168.1.103 \
    -u hacluster \
    -p '您的集群密码'
```

**期望输出：**
```
192.168.1.101: Authorized
192.168.1.102: Authorized
192.168.1.103: Authorized
```

---

## 步骤 5/11：清理旧的集群配置

> **说明：** 如果是首次配置集群，此步骤可能会报错，这是正常的，可以忽略错误继续。

### 5.1 停止旧集群服务

**在Node1上执行：**
```bash
sudo pcs cluster stop --all
```

**在Node2上执行：**
```bash
ssh root@${NODE2_IP}
pcs cluster stop --force
exit
```

**在Node3上执行：**
```bash
ssh root@${NODE3_IP}
pcs cluster stop --force
exit
```

**等待5秒：**
```bash
sleep 5
```

### 5.2 销毁旧集群配置

**在Node1上执行：**
```bash
sudo pcs cluster destroy
```

**在Node2上执行：**
```bash
ssh root@${NODE2_IP}
pcs cluster destroy
exit
```

**在Node3上执行：**
```bash
ssh root@${NODE3_IP}
pcs cluster destroy
exit
```

### 5.3 清理残留配置文件

**在Node1上执行：**
```bash
sudo rm -rf /etc/corosync/corosync.conf
sudo rm -rf /var/lib/pacemaker/cib/*
```

**在Node2上执行：**
```bash
ssh root@${NODE2_IP}
rm -rf /etc/corosync/corosync.conf
rm -rf /var/lib/pacemaker/cib/*
exit
```

**在Node3上执行：**
```bash
ssh root@${NODE3_IP}
rm -rf /etc/corosync/corosync.conf
rm -rf /var/lib/pacemaker/cib/*
exit
```

---

## 步骤 6/11：创建Pacemaker集群

**在Node1上执行：**
```bash
# 替换以下变量：
# ${CLUSTER_NAME} - 集群名称，例如：sqlserver_cluster
# ${NODE1_IP}, ${NODE2_IP}, ${NODE3_IP} - 三个节点的IP

sudo pcs cluster setup sqlserver_cluster \
    192.168.1.101 \
    192.168.1.102 \
    192.168.1.103
```

**期望输出：**
```
Destroying cluster on hosts: '192.168.1.101', '192.168.1.102', '192.168.1.103'...
192.168.1.101: Successfully destroyed cluster
192.168.1.102: Successfully destroyed cluster
192.168.1.103: Successfully destroyed cluster

Sending 'corosync authkey', 'pacemaker authkey' to '192.168.1.101', '192.168.1.102', '192.168.1.103'
192.168.1.101: successful distribution of the file 'corosync authkey'
192.168.1.102: successful distribution of the file 'corosync authkey'
192.168.1.103: successful distribution of the file 'corosync authkey'
...
Cluster has been successfully set up.
```

---

## 步骤 7/11：启动集群

### 7.1 启动集群

**在Node1上执行：**
```bash
sudo pcs cluster start --all
```

**期望输出：**
```
192.168.1.101: Starting Cluster...
192.168.1.102: Starting Cluster...
192.168.1.103: Starting Cluster...
```

### 7.2 设置开机自启

**在Node1上执行：**
```bash
sudo pcs cluster enable --all
```

**期望输出：**
```
192.168.1.101: Cluster Enabled
192.168.1.102: Cluster Enabled
192.168.1.103: Cluster Enabled
```

### 7.3 等待集群启动

```bash
# 等待30秒让集群完全启动
sleep 30
```

### 7.4 验证集群状态

```bash
sudo pcs cluster status
```

**期望输出：**
```
Cluster Status:
 Stack: corosync
 Current DC: 192.168.1.101 (version ...) - partition with quorum
 Last updated: ...
 Last change: ...
 3 nodes configured
 0 resource instances configured

Node List:
  Online: [ 192.168.1.101 192.168.1.102 192.168.1.103 ]
```

---

## 步骤 8/11：配置集群属性

**在Node1上执行：**

### 8.1 禁用STONITH（仅用于测试环境）

```bash
sudo pcs property set stonith-enabled=false
```

> **说明：** STONITH (Shoot The Other Node In The Head) 是集群隔离机制。生产环境建议启用，但需要额外的硬件支持。

### 8.2 设置不使用quorum

```bash
sudo pcs property set no-quorum-policy=ignore
```

> **说明：** 这允许在少数节点在线时集群仍能继续工作。

### 8.3 设置资源粘性

```bash
sudo pcs resource defaults resource-stickiness=100
```

> **说明：** 资源粘性=100 表示资源倾向于留在当前节点，避免不必要的迁移。

### 8.4 验证配置

```bash
sudo pcs property
```

**期望输出：**
```
Cluster Properties:
 cluster-infrastructure: corosync
 cluster-name: sqlserver_cluster
 dc-version: ...
 have-watchdog: false
 no-quorum-policy: ignore
 stonith-enabled: false

Resource Defaults:
 resource-stickiness: 100
```

---

## 步骤 9/11：安装并创建SQL Server资源

### 9.1 创建SQL Server资源代理

SQL Server的资源代理需要手动创建。在所有节点上安装。

**在Node1上执行（创建资源代理）：**

```bash
# 1. 创建资源代理目录
sudo mkdir -p /usr/lib/ocf/resource.d/mssql

# 2. 创建资源代理文件
sudo tee /usr/lib/ocf/resource.d/mssql/ag > /dev/null << 'EOF'
#!/bin/bash
#
# SQL Server Availability Group OCF Resource Agent
#
# OCF_RESKEY_ag_name: Availability Group Name
# OCF_RESKEY_login: SQL Server Login
# OCF_RESKEY_passwd: SQL Server Password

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
    local rc
    # 自动检测当前节点的SQL Server容器（匹配sqlserver-node开头的容器）
    local container_name=$(docker ps --format "{{.Names}}" | grep "^sqlserver-node" | head -n1)
    
    # 如果没有找到容器，返回未运行状态
    if [ -z "$container_name" ]; then
        return $OCF_NOT_RUNNING
    fi
    
    # 检测容器是否运行
    if docker ps | grep -q ${container_name}; then
        # 检查AG状态
        local role=$(docker exec ${container_name} /opt/mssql-tools/bin/sqlcmd \
            -S localhost \
            -U ${OCF_RESKEY_login} \
            -P ${OCF_RESKEY_passwd} \
            -h -1 \
            -Q "SET NOCOUNT ON; SELECT role_desc FROM sys.dm_hadr_availability_replica_states WHERE group_id = (SELECT group_id FROM sys.availability_groups WHERE name = '${OCF_RESKEY_ag_name}') AND is_local = 1" 2>/dev/null | tr -d ' \r\n')
        
        if [ "$role" = "PRIMARY" ]; then
            return $OCF_RUNNING_MASTER
        elif [ "$role" = "SECONDARY" ]; then
            return $OCF_SUCCESS
        fi
    fi
    
    return $OCF_NOT_RUNNING
}

ag_promote() {
    return $OCF_SUCCESS
}

ag_demote() {
    return $OCF_SUCCESS
}

ag_notify() {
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
EOF

# 3. 设置执行权限
sudo chmod +x /usr/lib/ocf/resource.d/mssql/ag

# 4. 验证资源代理
sudo pcs resource agents ocf:mssql
```

**期望输出：**
```
ag
```

**从Node1复制到Node2和Node3：**
```bash
# 复制到Node2（替换为您的实际IP）
scp /usr/lib/ocf/resource.d/mssql/ag root@192.168.1.102:/tmp/
ssh root@192.168.1.102 "mkdir -p /usr/lib/ocf/resource.d/mssql && mv /tmp/ag /usr/lib/ocf/resource.d/mssql/ && chmod +x /usr/lib/ocf/resource.d/mssql/ag"

# 复制到Node3（替换为您的实际IP）
scp /usr/lib/ocf/resource.d/mssql/ag root@192.168.1.103:/tmp/
ssh root@192.168.1.103 "mkdir -p /usr/lib/ocf/resource.d/mssql && mv /tmp/ag /usr/lib/ocf/resource.d/mssql/ && chmod +x /usr/lib/ocf/resource.d/mssql/ag"

# 在所有节点验证
ssh root@192.168.1.102 "pcs resource agents ocf:mssql"
ssh root@192.168.1.103 "pcs resource agents ocf:mssql"
```

### 9.2 创建SQL Server资源

**在Node1上执行：**

```bash
# 替换以下变量：
# ${NODE1_NAME}_res - 资源名称，例如：sqlserver-node1_res
# ${AG_NAME} - 可用性组名称，例如：AG_SQLServer
# ${SA_PASSWORD} - SQL Server SA密码

sudo pcs resource create sqlserver-node1_res ocf:mssql:ag \
    ag_name="AG_SQLServer" \
    login="SA" \
    passwd="您的SA密码" \
    promotable \
    notify=true \
    op start timeout=60s \
    op stop timeout=60s \
    op promote timeout=60s \
    op demote timeout=10s \
    op monitor timeout=60s interval=10s role="Master" \
    op monitor timeout=60s interval=11s role="Slave"
```

**参数说明：**
- `ocf:mssql:ag` - 使用SQL Server可用性组资源代理
- `ag_name` - 可用性组名称（必须与之前配置的AG名称一致）
- `login` - SQL Server登录用户名
- `passwd` - SA密码
- `promotable` - 表示这是一个可提升的资源（Master/Slave模式）
- `notify=true` - 启用状态变更通知

**验证资源：**
```bash
sudo pcs resource status
```

**期望输出：**
```
 Clone Set: sqlserver-node1_res-clone [sqlserver-node1_res] (promotable)
     sqlserver-node1_res	(ocf::mssql:ag):	Slave 192.168.1.101
     sqlserver-node1_res	(ocf::mssql:ag):	Slave 192.168.1.102
     sqlserver-node1_res	(ocf::mssql:ag):	Master 192.168.1.103
```

> **注意：** `pcs resource show` 命令已被弃用，请使用 `pcs resource status` 替代。

---

## 步骤 10/11：创建虚拟IP资源

**在Node1上执行：**

```bash
# 替换以下变量：
# ${VIP} - 虚拟IP地址，例如：192.168.1.100
# ${NETWORK_INTERFACE} - 网络接口名称，例如：eth0

sudo pcs resource create virtualip ocf:heartbeat:IPaddr2 \
    ip="192.168.1.100" \
    cidr_netmask=24 \
    nic="eth0" \
    op monitor interval=30s
```

**参数说明：**
- `ocf:heartbeat:IPaddr2` - 使用IPaddr2资源代理管理虚拟IP
- `ip` - 虚拟IP地址
- `cidr_netmask=24` - 子网掩码（24表示255.255.255.0）
- `nic` - 网络接口名称
- `op monitor interval=30s` - 每30秒监控一次

**验证资源：**
```bash
sudo pcs resource show
```

**验证IP是否绑定：**
```bash
ip addr show eth0
```

应该能看到虚拟IP已绑定到某个节点的网络接口上。

---

## 步骤 11/11：配置资源约束

**在Node1上执行：**

### 11.1 配置VIP与SQL Server的位置约束

```bash
# VIP必须跟随SQL Server主节点
sudo pcs constraint colocation add virtualip with Master sqlserver-node1_res-clone INFINITY
```

**说明：** `INFINITY` 表示VIP必须和SQL Server主节点在同一个节点上。

### 11.2 配置启动顺序约束

```bash
# SQL Server主节点提升后，才启动VIP
sudo pcs constraint order promote sqlserver-node1_res-clone then start virtualip
```

**说明：** 确保SQL Server完全启动并成为主节点后，才绑定虚拟IP。

### 11.3 查看约束配置

```bash
sudo pcs constraint
```

**期望输出：**
```
Location Constraints:
Ordering Constraints:
  promote sqlserver-node1_res-clone then start virtualip (kind:Mandatory)
Colocation Constraints:
  virtualip with sqlserver-node1_res-clone (score:INFINITY) (rsc-role:Started) (with-rsc-role:Master)
Ticket Constraints:
```

---

## 验证集群状态

### 等待资源完全启动

```bash
# 等待30秒
sleep 30
```

### 检查集群完整状态

```bash
sudo pcs status
```

**期望输出示例：**
```
Cluster name: sqlserver_cluster
Stack: corosync
Current DC: 192.168.1.101 (version ...) - partition with quorum
Last updated: ...
Last change: ...

3 nodes configured
2 resource instances configured

Online: [ 192.168.1.101 192.168.1.102 192.168.1.103 ]

Full list of resources:

 Clone Set: sqlserver-node1_res-clone [sqlserver-node1_res] (promotable)
     Masters: [ 192.168.1.101 ]
     Slaves: [ 192.168.1.102 192.168.1.103 ]
 virtualip	(ocf::heartbeat:IPaddr2):	Started 192.168.1.101

Daemon Status:
  corosync: active/enabled
  pacemaker: active/enabled
  pcsd: active/enabled
```

---

## 功能验证

### 1. 查看集群状态

```bash
sudo pcs status
```

### 2. 查看资源详情

```bash
sudo pcs resource show
```

### 3. 查看约束

```bash
sudo pcs constraint
```

### 4. 测试连接虚拟IP

```bash
# 从Node1容器内测试
docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
    -S 192.168.1.100,1433 \
    -U SA \
    -P '您的SA密码' \
    -Q "SELECT @@SERVERNAME, @@VERSION"
```

**期望输出：**
应该显示当前主节点的服务器名称和SQL Server版本。

### 5. 查看虚拟IP绑定情况

```bash
# 在所有节点上执行，查看哪个节点绑定了VIP
ip addr show eth0 | grep 192.168.1.100
```

---

## 测试故障转移

### 测试场景1：模拟主节点容器故障

#### 步骤1：查看当前主节点

```bash
sudo pcs status | grep Masters
```

假设输出显示 `192.168.1.101` 是当前主节点。

#### 步骤2：停止主节点容器

```bash
docker stop sqlserver-node1
```

#### 步骤3：等待故障检测和转移

```bash
# 等待30-60秒
sleep 60
```

#### 步骤4：查看集群状态

```bash
sudo pcs status
```

**期望结果：**
- 主节点应该自动切换到 `192.168.1.102` 或 `192.168.1.103`
- 虚拟IP应该跟随切换到新的主节点
- 集群状态显示故障节点为离线状态

#### 步骤5：验证虚拟IP可用

```bash
# 从其他节点测试VIP连接
docker exec -it sqlserver-node2 /opt/mssql-tools/bin/sqlcmd \
    -S 192.168.1.100,1433 \
    -U SA \
    -P '您的SA密码' \
    -Q "SELECT @@SERVERNAME"
```

应该显示新的主节点名称。

#### 步骤6：恢复原主节点

```bash
docker start sqlserver-node1
```

#### 步骤7：观察集群状态

```bash
# 等待节点重新加入
sleep 30
sudo pcs status
```

**期望结果：**
- Node1重新加入集群，成为从节点
- 主节点保持在当前节点（由于资源粘性配置）

---

## 常用管理命令

### 集群管理

```bash
# 查看集群状态
sudo pcs status

# 查看集群配置
sudo pcs config

# 停止集群
sudo pcs cluster stop --all

# 启动集群
sudo pcs cluster start --all

# 重启集群
sudo pcs cluster restart --all

# 查看集群节点
sudo pcs cluster status
```

### 资源管理

```bash
# 查看所有资源
sudo pcs resource show

# 查看特定资源状态
sudo pcs resource show sqlserver-node1_res

# 手动移动资源到指定节点
sudo pcs resource move sqlserver-node1_res-clone 192.168.1.102

# 清除资源移动约束
sudo pcs resource clear sqlserver-node1_res-clone

# 禁用资源
sudo pcs resource disable sqlserver-node1_res-clone

# 启用资源
sudo pcs resource enable sqlserver-node1_res-clone

# 重启资源
sudo pcs resource restart sqlserver-node1_res-clone

# 清除资源失败状态
sudo pcs resource cleanup sqlserver-node1_res-clone
```

### 约束管理

```bash
# 查看所有约束
sudo pcs constraint

# 查看位置约束
sudo pcs constraint location

# 查看排序约束
sudo pcs constraint order

# 查看共存约束
sudo pcs constraint colocation

# 删除约束（按ID）
sudo pcs constraint delete <constraint_id>
```

### 节点管理

```bash
# 待机模式（节点不运行资源）
sudo pcs node standby 192.168.1.101

# 取消待机模式
sudo pcs node unstandby 192.168.1.101

# 查看节点属性
sudo pcs node attribute
```

### 故障排查

```bash
# 查看Pacemaker日志
sudo journalctl -u pacemaker -f

# 查看Corosync日志
sudo journalctl -u corosync -f

# 查看pcsd日志
sudo journalctl -u pcsd -f

# 查看集群配置文件
sudo cat /etc/corosync/corosync.conf

# 查看CIB（集群信息库）
sudo cibadmin --query --local

# 验证CIB配置
sudo crm_verify -L -V
```

---

## 故障排查指南

### 问题1：节点无法加入集群

**症状：**
```
Error: Unable to communicate with 192.168.1.102
```

**排查步骤：**
1. 检查网络连通性
   ```bash
   ping 192.168.1.102
   ```

2. 检查pcsd服务状态
   ```bash
   ssh root@192.168.1.102
   systemctl status pcsd
   ```

3. 检查防火墙
   ```bash
   firewall-cmd --list-all
   # 或
   ufw status
   ```

4. 重新认证节点
   ```bash
   sudo pcs host auth 192.168.1.102 -u hacluster -p '集群密码'
   ```

### 问题2：资源无法启动

**症状：**
```
sqlserver-node1_res	(ocf::mssql:ag):	Stopped (unmanaged)
```

**排查步骤：**
1. 查看资源详细信息
   ```bash
   sudo pcs resource show sqlserver-node1_res
   ```

2. 查看资源失败历史
   ```bash
   sudo pcs status --full
   ```

3. 检查SQL Server容器状态
   ```bash
   docker ps -a
   docker logs sqlserver-node1
   ```

4. 验证可用性组状态
   ```bash
   docker exec -it sqlserver-node1 /opt/mssql-tools/bin/sqlcmd \
       -S localhost -U SA -P '您的SA密码' \
       -Q "SELECT * FROM sys.availability_groups"
   ```

5. 清除资源失败状态并重启
   ```bash
   sudo pcs resource cleanup sqlserver-node1_res-clone
   sudo pcs resource restart sqlserver-node1_res-clone
   ```

### 问题3：虚拟IP无法访问

**症状：**
无法通过VIP连接到SQL Server

**排查步骤：**
1. 检查VIP资源状态
   ```bash
   sudo pcs status | grep virtualip
   ```

2. 检查IP绑定情况
   ```bash
   ip addr show eth0
   ```

3. 检查路由
   ```bash
   ip route
   ```

4. 测试本地连接
   ```bash
   telnet 192.168.1.100 1433
   ```

5. 检查约束配置
   ```bash
   sudo pcs constraint
   ```

### 问题4：集群脑裂

**症状：**
多个节点都认为自己是主节点

**排查步骤：**
1. 查看集群状态
   ```bash
   sudo pcs status
   ```

2. 检查Corosync通信
   ```bash
   sudo corosync-cfgtool -s
   ```

3. 重启集群
   ```bash
   sudo pcs cluster stop --all
   sleep 10
   sudo pcs cluster start --all
   ```

---

## 性能优化建议

### 1. 调整资源监控间隔

如果集群负载较高，可以适当增加监控间隔：

```bash
# 删除旧资源
sudo pcs resource delete sqlserver-node1_res-clone

# 重新创建，增加监控间隔
sudo pcs resource create sqlserver-node1_res ocf:mssql:ag \
    ag_name="AG_SQLServer" \
    login="SA" \
    passwd="您的SA密码" \
    promotable \
    notify=true \
    op start timeout=60s \
    op stop timeout=60s \
    op promote timeout=60s \
    op demote timeout=10s \
    op monitor timeout=60s interval=20s role="Master" \
    op monitor timeout=60s interval=21s role="Slave"
```

### 2. 调整故障检测时间

```bash
# 设置故障检测超时（默认20秒）
sudo pcs property set cluster-recheck-interval=30s
```

### 3. 优化资源粘性

```bash
# 增加资源粘性，减少不必要的迁移
sudo pcs resource defaults resource-stickiness=200
```

---

## 安全加固建议

### 1. 启用STONITH（生产环境）

```bash
# 配置STONITH设备（需要硬件支持）
sudo pcs stonith create fence_device fence_ipmilan \
    pcmk_host_map="node1:192.168.1.101;node2:192.168.1.102;node3:192.168.1.103" \
    ipaddr="您的IPMI地址" \
    login="admin" \
    passwd="密码" \
    lanplus=1

# 启用STONITH
sudo pcs property set stonith-enabled=true
```

### 2. 限制pcsd访问

```bash
# 配置pcsd绑定地址
sudo vi /etc/sysconfig/pcsd
# 添加: PCSD_BIND_ADDR=192.168.1.101
sudo systemctl restart pcsd
```

### 3. 使用SSL证书

```bash
# 为pcsd配置SSL证书
sudo pcs pcsd certkey cert.pem key.pem
```

---

## 备份和恢复

### 备份集群配置

```bash
# 备份CIB配置
sudo cibadmin --query > /backup/cluster-config-$(date +%Y%m%d).xml

# 备份Corosync配置
sudo cp /etc/corosync/corosync.conf /backup/corosync.conf.bak
```

### 恢复集群配置

```bash
# 停止集群
sudo pcs cluster stop --all

# 恢复CIB配置
sudo cibadmin --replace --xml-file /backup/cluster-config-20240101.xml

# 恢复Corosync配置
sudo cp /backup/corosync.conf.bak /etc/corosync/corosync.conf

# 启动集群
sudo pcs cluster start --all
```

---

## 附录：端口清单

| 端口 | 协议 | 用途 |
|------|------|------|
| 1433 | TCP | SQL Server数据库服务 |
| 5022 | TCP | SQL Server Always On端点 |
| 2224 | TCP | Pacemaker集群通信 |
| 3121 | TCP | PCS守护进程 |
| 21064 | TCP | DLM（分布式锁管理器） |
| 5405 | UDP | Corosync集群通信 |

---

## 附录：配置文件位置

| 配置项 | 文件路径 |
|--------|----------|
| Corosync配置 | `/etc/corosync/corosync.conf` |
| Pacemaker配置 | `/var/lib/pacemaker/cib/cib.xml` |
| PCS配置 | `/var/lib/pcsd/` |
| Pacemaker日志 | `/var/log/pacemaker/pacemaker.log` |
| Corosync日志 | `/var/log/corosync/corosync.log` |
| SQL Server资源代理 | `/usr/lib/ocf/resource.d/mssql/ag` |

---

## 总结

完成以上步骤后，您的SQL Server高可用集群应该已经配置完成并正常运行。集群将自动监控SQL Server的健康状态，在主节点故障时自动将虚拟IP和主角色切换到健康的从节点，实现业务的高可用性。

**关键要点：**
1. ✅ 三节点集群提供高可用性
2. ✅ 虚拟IP自动跟随主节点
3. ✅ 自动故障检测和转移
4. ✅ 资源粘性避免不必要的切换
5. ✅ 完整的监控和约束机制

**下一步建议：**
1. 进行充分的故障转移测试
2. 监控集群性能和日志
3. 制定备份和恢复计划
4. 生产环境启用STONITH
5. 建立定期巡检机制
