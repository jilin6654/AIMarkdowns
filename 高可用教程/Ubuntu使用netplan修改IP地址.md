# Ubuntu使用netplan修改IP地址

## 概述

Netplan是Ubuntu 17.10及更高版本中使用的网络配置工具，它使用YAML格式的配置文件来管理网络设置。本文档将详细介绍如何使用netplan修改Ubuntu系统的IP地址。

## 环境要求

- Ubuntu 17.10 或更高版本
- root权限或sudo权限

## 配置文件位置

netplan的配置文件位于以下目录：
```
/etc/netplan/
```

常见的配置文件名：
- `01-netcfg.yaml`
- `50-cloud-init.yaml`
- `00-installer-config.yaml`

## 查看当前网络配置

### 1. 查看网络接口名称

```bash
ip addr show
# 或者
ip link show
```

### 2. 查看现有netplan配置

```bash
ls /etc/netplan/
cat /etc/netplan/*.yaml
```

## 配置静态IP地址

### 1. 备份原配置文件

```bash
sudo cp /etc/netplan/00-installer-config.yaml /etc/netplan/00-installer-config.yaml.bak
```

### 2. 编辑配置文件

```bash
sudo nano /etc/netplan/00-installer-config.yaml
# 或使用vim
sudo vim /etc/netplan/00-installer-config.yaml
```

### 3. 静态IP配置示例

```yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    ens33:  # 网络接口名称，根据实际情况修改
      dhcp4: no
      dhcp6: no
      addresses:
        - 192.168.1.100/24  # IP地址/子网掩码
      gateway4: 192.168.1.1  # 默认网关
      nameservers:
        addresses:
          - 8.8.8.8  # DNS服务器
          - 114.114.114.114
```

### 4. 新版本配置（Ubuntu 20.04及以后）

```yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    ens33:
      dhcp4: no
      dhcp6: no
      addresses:
        - 192.168.1.100/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses:
          - 8.8.8.8
          - 114.114.114.114
```

## 配置DHCP动态IP

```yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    ens33:
      dhcp4: yes
      dhcp6: no
```

## 配置多个IP地址

```yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    ens33:
      dhcp4: no
      addresses:
        - 192.168.1.100/24
        - 192.168.1.101/24
        - 192.168.1.102/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses:
          - 8.8.8.8
          - 114.114.114.114
```

## 应用配置

### 1. 测试配置文件语法

```bash
sudo netplan try
```

此命令会应用配置并等待120秒，如果配置有问题或网络中断，会自动回滚到之前的配置。

### 2. 应用配置

```bash
sudo netplan apply
```

### 3. 生成调试信息

```bash
sudo netplan --debug apply
```

## 常见问题排查

### 1. 检查配置文件格式

netplan使用YAML格式，注意以下几点：
- 使用空格缩进，不要使用Tab键
- 每级缩进使用2个空格
- 冒号后面要有空格

### 2. 验证配置文件

```bash
sudo netplan generate
```

如果没有错误输出，说明配置文件格式正确。

### 3. 查看详细日志

```bash
sudo journalctl -u systemd-networkd
```

### 4. 重启网络服务

如果配置不生效，可以尝试重启网络服务：

```bash
sudo systemctl restart systemd-networkd
```

## 配置示例汇总

### 示例1：基本静态IP配置

```yaml
network:
  version: 2
  ethernets:
    ens33:
      addresses:
        - 192.168.1.100/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses: [8.8.8.8, 114.114.114.114]
```

### 示例2：多网卡配置

```yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    ens33:
      dhcp4: no
      addresses:
        - 192.168.1.100/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses:
          - 8.8.8.8
    ens34:
      dhcp4: no
      addresses:
        - 10.0.0.100/24
      nameservers:
        addresses:
          - 114.114.114.114
```

### 示例3：WiFi配置

```yaml
network:
  version: 2
  renderer: networkd
  wifis:
    wlan0:
      dhcp4: no
      dhcp6: no
      addresses:
        - 192.168.1.100/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses:
          - 8.8.8.8
      access-points:
        "WiFi-SSID":
          password: "wifi-password"
```

## 注意事项

1. **YAML格式敏感**：确保使用空格而非Tab键进行缩进
2. **网络接口名称**：不同系统的网络接口名称可能不同（如ens33、eth0、enp0s3等）
3. **子网掩码格式**：使用CIDR格式（如/24表示255.255.255.0）
4. **网关配置**：Ubuntu 20.04及以后版本使用`routes`替代`gateway4`
5. **备份配置**：修改前务必备份原配置文件
6. **测试先行**：使用`netplan try`而非直接`netplan apply`，避免配置错误导致网络中断

## 回滚配置

如果新配置导致网络问题：

```bash
# 恢复备份
sudo cp /etc/netplan/00-installer-config.yaml.bak /etc/netplan/00-installer-config.yaml

# 应用原配置
sudo netplan apply
```

## 禁用cloud-init网络配置（如适用）

如果系统使用cloud-init管理网络，需要禁用它：

```bash
sudo nano /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
```

添加以下内容：
```yaml
network: {config: disabled}
```

## 参考命令速查

```bash
# 查看网络接口
ip addr show

# 查看配置文件
ls /etc/netplan/

# 测试配置
sudo netplan try

# 应用配置
sudo netplan apply

# 调试模式应用
sudo netplan --debug apply

# 生成配置
sudo netplan generate

# 查看网络状态
sudo networkctl status

# 重启网络服务
sudo systemctl restart systemd-networkd
```

## 总结

使用netplan修改Ubuntu的IP地址主要包括以下步骤：
1. 确定网络接口名称
2. 备份现有配置
3. 编辑netplan配置文件
4. 使用正确的YAML格式配置IP、网关和DNS
5. 测试并应用配置
6. 验证网络连接

通过netplan，可以实现统一、简洁的网络配置管理，是Ubuntu现代网络配置的标准方式。
