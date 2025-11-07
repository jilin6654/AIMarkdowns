#!/bin/bash

# 修改网卡IP地址脚本
# 使用netplan配置ens18网卡

set -e

echo "=================================="
echo "  网卡IP地址配置脚本"
echo "  网卡: ens18"
echo "=================================="
echo ""

# 检查是否以root权限运行
if [ "$EUID" -ne 0 ]; then 
    echo "错误: 请使用root权限运行此脚本"
    echo "使用方法: sudo bash $0"
    exit 1
fi

# 检查netplan是否安装
if ! command -v netplan &> /dev/null; then
    echo "错误: 未找到netplan命令，请先安装netplan"
    exit 1
fi

# 输入IP地址
read -p "请输入IP地址 (例如: 192.168.1.100): " IP_ADDRESS
if [ -z "$IP_ADDRESS" ]; then
    echo "错误: IP地址不能为空"
    exit 1
fi

# 验证IP地址格式
if ! [[ $IP_ADDRESS =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "错误: IP地址格式不正确"
    exit 1
fi

# 输入子网掩码位数
read -p "请输入子网掩码位数 (例如: 24): " NETMASK
if [ -z "$NETMASK" ]; then
    echo "错误: 子网掩码不能为空"
    exit 1
fi

# 验证子网掩码
if ! [[ $NETMASK =~ ^[0-9]+$ ]] || [ "$NETMASK" -lt 1 ] || [ "$NETMASK" -gt 32 ]; then
    echo "错误: 子网掩码必须在1-32之间"
    exit 1
fi

# 输入网关地址
read -p "请输入网关地址 (例如: 192.168.1.1): " GATEWAY
if [ -z "$GATEWAY" ]; then
    echo "错误: 网关地址不能为空"
    exit 1
fi

# 验证网关地址格式
if ! [[ $GATEWAY =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "错误: 网关地址格式不正确"
    exit 1
fi

# 输入DNS服务器
read -p "请输入DNS服务器 (默认: 223.5.5.5，多个DNS用逗号分隔): " DNS_INPUT
if [ -z "$DNS_INPUT" ]; then
    DNS_INPUT="223.5.5.5"
fi

# 处理DNS列表
IFS=',' read -ra DNS_ARRAY <<< "$DNS_INPUT"
DNS_LIST=""
for dns in "${DNS_ARRAY[@]}"; do
    # 去除空格
    dns=$(echo "$dns" | xargs)
    # 验证DNS格式
    if ! [[ $dns =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "警告: DNS地址 '$dns' 格式不正确，已跳过"
        continue
    fi
    if [ -z "$DNS_LIST" ]; then
        DNS_LIST="        - $dns"
    else
        DNS_LIST="$DNS_LIST\n        - $dns"
    fi
done

if [ -z "$DNS_LIST" ]; then
    echo "错误: 没有有效的DNS服务器"
    exit 1
fi

echo ""
echo "=================================="
echo "配置信息确认:"
echo "网卡: ens18"
echo "IP地址: $IP_ADDRESS/$NETMASK"
echo "网关: $GATEWAY"
echo "DNS: $DNS_INPUT"
echo "=================================="
echo ""

read -p "确认以上配置无误? (y/n): " CONFIRM
if [ "$CONFIRM" != "y" ] && [ "$CONFIRM" != "Y" ]; then
    echo "操作已取消"
    exit 0
fi

# 备份现有配置
NETPLAN_DIR="/etc/netplan"
BACKUP_DIR="/etc/netplan/backup"
mkdir -p "$BACKUP_DIR"

echo ""
echo "正在备份现有配置..."
if ls $NETPLAN_DIR/*.yaml 1> /dev/null 2>&1; then
    cp $NETPLAN_DIR/*.yaml "$BACKUP_DIR/" 2>/dev/null || true
    echo "配置文件已备份至: $BACKUP_DIR"
fi

# 创建新的netplan配置文件
NETPLAN_FILE="/etc/netplan/01-netcfg.yaml"

echo "正在生成新的配置文件..."
cat > "$NETPLAN_FILE" << EOF
network:
  version: 2
  renderer: networkd
  ethernets:
    ens18:
      dhcp4: no
      addresses:
        - $IP_ADDRESS/$NETMASK
      routes:
        - to: default
          via: $GATEWAY
      nameservers:
        addresses:
$(echo -e "$DNS_LIST")
EOF

echo "配置文件已生成: $NETPLAN_FILE"
echo ""
echo "配置文件内容:"
cat "$NETPLAN_FILE"
echo ""

# 验证配置文件
echo "正在验证配置..."
if netplan try --timeout 5; then
    echo "配置验证失败，正在恢复备份..."
    if [ -f "$BACKUP_DIR/*.yaml" ]; then
        cp $BACKUP_DIR/*.yaml $NETPLAN_DIR/
    fi
    exit 1
fi

# 应用配置
echo "正在应用网络配置..."
netplan apply

echo ""
echo "=================================="
echo "网络配置已成功应用!"
echo "=================================="
echo ""
echo "当前网络信息:"
ip addr show ens18
echo ""
echo "如需回滚配置，备份文件位于: $BACKUP_DIR"
echo ""
