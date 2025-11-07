#!/bin/bash

###############################################################################
# SQL Server 2017 Docker 安装脚本
# 功能：快速部署 SQL Server 2017 容器
###############################################################################

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 默认配置
DEFAULT_PORT=1433
DEFAULT_DATA_DIR="/usr/mssql"

# 打印带颜色的消息
print_info() {
    echo -e "${BLUE}[信息]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[成功]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[警告]${NC} $1"
}

print_error() {
    echo -e "${RED}[错误]${NC} $1"
}

# 打印标题
print_header() {
    echo -e "${GREEN}"
    echo "╔════════════════════════════════════════════════════════════╗"
    echo "║                                                            ║"
    echo "║          SQL Server 2017 Docker 安装脚本                   ║"
    echo "║                                                            ║"
    echo "╚════════════════════════════════════════════════════════════╝"
    echo -e "${NC}"
}

# 检查是否为 root 用户
check_root() {
    if [ "$EUID" -ne 0 ]; then
        print_warning "建议使用 root 权限运行此脚本"
        read -p "是否继续？(y/n): " continue_choice
        if [ "$continue_choice" != "y" ] && [ "$continue_choice" != "Y" ]; then
            print_error "脚本已取消"
            exit 1
        fi
    fi
}

# 检查 Docker 是否安装
check_docker() {
    print_info "检查 Docker 安装状态..."
    
    if ! command -v docker &> /dev/null; then
        print_error "Docker 未安装"
        echo ""
        print_info "请先安装 Docker："
        echo "  curl -fsSL https://get.docker.com | sh"
        echo "  或访问: https://docs.docker.com/engine/install/"
        exit 1
    fi
    
    # 检查 Docker 服务是否运行
    if ! docker info &> /dev/null; then
        print_error "Docker 服务未运行"
        print_info "尝试启动 Docker 服务..."
        sudo systemctl start docker
        
        if ! docker info &> /dev/null; then
            print_error "无法启动 Docker 服务，请手动检查"
            exit 1
        fi
    fi
    
    print_success "Docker 已安装并运行"
    docker --version
}

# 验证 SA 密码强度
validate_password() {
    local password=$1
    local length=${#password}
    
    # SQL Server 密码要求：
    # - 至少 8 个字符
    # - 包含大写字母、小写字母、数字和特殊字符中的至少 3 种
    
    if [ $length -lt 8 ]; then
        print_error "密码长度至少为 8 个字符"
        return 1
    fi
    
    local has_upper=$(echo "$password" | grep -c '[A-Z]' || true)
    local has_lower=$(echo "$password" | grep -c '[a-z]' || true)
    local has_digit=$(echo "$password" | grep -c '[0-9]' || true)
    local has_special=$(echo "$password" | grep -c '[^A-Za-z0-9]' || true)
    
    local complexity=$((has_upper + has_lower + has_digit + has_special))
    
    if [ $complexity -lt 3 ]; then
        print_error "密码必须包含以下类型中的至少 3 种："
        echo "  - 大写字母 (A-Z)"
        echo "  - 小写字母 (a-z)"
        echo "  - 数字 (0-9)"
        echo "  - 特殊字符 (!@#$%^&*等)"
        return 1
    fi
    
    return 0
}

# 获取配置信息
get_configuration() {
    print_info "请配置 SQL Server 容器信息"
    echo ""
    
    # 容器名称
    while true; do
        read -p "请输入容器名称: " CONTAINER_NAME
        if [ -z "$CONTAINER_NAME" ]; then
            print_error "容器名称不能为空"
            continue
        fi
        
        # 检查容器名是否已存在
        if docker ps -a --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
            print_error "容器名称 '$CONTAINER_NAME' 已存在"
            read -p "是否删除现有容器？(y/n): " remove_existing
            if [ "$remove_existing" = "y" ] || [ "$remove_existing" = "Y" ]; then
                print_info "停止并删除现有容器..."
                docker stop "$CONTAINER_NAME" 2>/dev/null || true
                docker rm "$CONTAINER_NAME" 2>/dev/null || true
                print_success "现有容器已删除"
                break
            else
                continue
            fi
        else
            break
        fi
    done
    
    # SA 密码
    while true; do
        read -sp "请输入 SA 密码（至少8位，包含大小写、数字、特殊字符中至少3种）: " SA_PASSWORD
        echo ""
        
        if [ -z "$SA_PASSWORD" ]; then
            print_error "密码不能为空"
            continue
        fi
        
        if validate_password "$SA_PASSWORD"; then
            read -sp "请再次确认 SA 密码: " SA_PASSWORD_CONFIRM
            echo ""
            
            if [ "$SA_PASSWORD" = "$SA_PASSWORD_CONFIRM" ]; then
                print_success "密码验证通过"
                break
            else
                print_error "两次输入的密码不一致"
            fi
        fi
    done
    
    # 端口配置
    read -p "请输入端口 [默认: $DEFAULT_PORT]: " PORT
    PORT=${PORT:-$DEFAULT_PORT}
    
    # 检查端口是否被占用
    if netstat -tuln 2>/dev/null | grep -q ":${PORT} " || ss -tuln 2>/dev/null | grep -q ":${PORT} "; then
        print_warning "端口 $PORT 可能已被占用"
        read -p "是否继续使用此端口？(y/n): " continue_port
        if [ "$continue_port" != "y" ] && [ "$continue_port" != "Y" ]; then
            read -p "请输入新的端口号: " PORT
        fi
    fi
    
    # 数据目录
    DATA_DIR="${DEFAULT_DATA_DIR}/${CONTAINER_NAME}"
    read -p "请输入数据持久化目录 [默认: $DATA_DIR]: " custom_dir
    if [ -n "$custom_dir" ]; then
        DATA_DIR="$custom_dir"
    fi
    
    # 创建数据目录
    if [ ! -d "$DATA_DIR" ]; then
        print_info "创建数据目录: $DATA_DIR"
        sudo mkdir -p "$DATA_DIR"
    fi
    
    # 实例名称配置（可选）
    echo ""
    print_info "数据库实例名称配置（可选，直接回车跳过）"
    read -p "请输入 SQL Server 实例名称 [默认: MSSQLSERVER]: " INSTANCE_NAME
    
    if [ -n "$INSTANCE_NAME" ]; then
        INSTANCE_CONFIG="-e \"MSSQL_INSTANCE_NAME=$INSTANCE_NAME\""
        print_info "实例名称: $INSTANCE_NAME"
    else
        INSTANCE_NAME="MSSQLSERVER"
        INSTANCE_CONFIG=""
        print_info "实例名称: $INSTANCE_NAME (默认实例)"
    fi
    
    # 资源限制配置（可选）
    echo ""
    print_info "资源限制配置（可选，直接回车跳过）"
    read -p "请输入 CPU 核心数限制 [默认: 无限制]: " CPU_LIMIT
    read -p "请输入最大内存限制（如: 2g, 512m）[默认: 无限制]: " MEMORY_LIMIT
    
    if [ -n "$CPU_LIMIT" ]; then
        CPU_CONFIG="--cpus=$CPU_LIMIT"
        print_info "CPU 限制: $CPU_LIMIT 核"
    else
        CPU_CONFIG=""
        print_info "CPU 限制: 无限制"
    fi
    
    if [ -n "$MEMORY_LIMIT" ]; then
        MEMORY_CONFIG="--memory=$MEMORY_LIMIT"
        print_info "内存限制: $MEMORY_LIMIT"
    else
        MEMORY_CONFIG=""
        print_info "内存限制: 无限制"
    fi
    
    # 配置确认
    echo ""
    print_info "=== 配置信息确认 ==="
    echo "容器名称: $CONTAINER_NAME"
    echo "实例名称: $INSTANCE_NAME"
    echo "SA 密码: ********"
    echo "端口映射: ${PORT}:1433"
    echo "数据目录: $DATA_DIR"
    echo "镜像版本: mcr.microsoft.com/mssql/server:2017-latest"
    if [ -n "$CPU_LIMIT" ]; then
        echo "CPU 限制: $CPU_LIMIT 核"
    else
        echo "CPU 限制: 无限制"
    fi
    if [ -n "$MEMORY_LIMIT" ]; then
        echo "内存限制: $MEMORY_LIMIT"
    else
        echo "内存限制: 无限制"
    fi
    echo ""
    
    read -p "确认以上配置并开始安装？(y/n): " confirm
    if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
        print_error "安装已取消"
        exit 0
    fi
}

# 拉取 SQL Server 镜像
pull_image() {
    print_info "拉取 SQL Server 2017 镜像..."
    echo ""
    
    if docker pull mcr.microsoft.com/mssql/server:2017-latest; then
        print_success "镜像拉取成功"
    else
        print_error "镜像拉取失败"
        exit 1
    fi
}

# 启动 SQL Server 容器
start_container() {
    print_info "启动 SQL Server 容器..."
    echo ""
    
    # 构建 Docker 命令
    DOCKER_CMD="docker run -d \
        --name \"$CONTAINER_NAME\" \
        -e \"ACCEPT_EULA=Y\" \
        -e \"SA_PASSWORD=$SA_PASSWORD\" \
        -e \"MSSQL_PID=Express\" \
        -p \"${PORT}:1433\" \
        -v \"${DATA_DIR}:/var/opt/mssql\" \
        --restart unless-stopped"
    
    # 添加实例名称参数
    if [ -n "$INSTANCE_CONFIG" ]; then
        DOCKER_CMD="$DOCKER_CMD $INSTANCE_CONFIG"
    fi
    
    # 添加资源限制参数
    if [ -n "$CPU_CONFIG" ]; then
        DOCKER_CMD="$DOCKER_CMD $CPU_CONFIG"
    fi
    
    if [ -n "$MEMORY_CONFIG" ]; then
        DOCKER_CMD="$DOCKER_CMD $MEMORY_CONFIG"
    fi
    
    DOCKER_CMD="$DOCKER_CMD mcr.microsoft.com/mssql/server:2017-latest"
    
    # 执行命令
    eval $DOCKER_CMD
    
    if [ $? -eq 0 ]; then
        print_success "容器启动成功"
    else
        print_error "容器启动失败"
        exit 1
    fi
}

# 等待 SQL Server 就绪
wait_for_sqlserver() {
    print_info "等待 SQL Server 启动..."
    
    local max_attempts=30
    local attempt=0
    
    while [ $attempt -lt $max_attempts ]; do
        if docker logs "$CONTAINER_NAME" 2>&1 | grep -q "SQL Server is now ready for client connections"; then
            print_success "SQL Server 已就绪"
            return 0
        fi
        
        attempt=$((attempt + 1))
        echo -n "."
        sleep 2
    done
    
    echo ""
    print_warning "等待超时，但容器可能仍在启动中"
    print_info "可以使用以下命令查看日志："
    echo "  docker logs -f $CONTAINER_NAME"
}

# 显示完成信息
show_completion_info() {
    echo ""
    print_success "=========================================="
    print_success "  SQL Server 2017 安装完成！"
    print_success "=========================================="
    echo ""
    echo "连接信息："
    if [ "$INSTANCE_NAME" = "MSSQLSERVER" ]; then
        echo "  服务器地址: localhost,${PORT}"
    else
        echo "  服务器地址: localhost,${PORT}\\${INSTANCE_NAME}"
    fi
    echo "  实例名称: $INSTANCE_NAME"
    echo "  用户名: sa"
    echo "  密码: ********"
    echo "  容器名称: $CONTAINER_NAME"
    echo "  数据目录: $DATA_DIR"
    if [ -n "$CPU_LIMIT" ]; then
        echo "  CPU 限制: $CPU_LIMIT 核"
    fi
    if [ -n "$MEMORY_LIMIT" ]; then
        echo "  内存限制: $MEMORY_LIMIT"
    fi
    echo ""
    echo "常用命令："
    echo "  查看容器状态: docker ps | grep $CONTAINER_NAME"
    echo "  查看日志: docker logs -f $CONTAINER_NAME"
    echo "  停止容器: docker stop $CONTAINER_NAME"
    echo "  启动容器: docker start $CONTAINER_NAME"
    echo "  重启容器: docker restart $CONTAINER_NAME"
    echo "  删除容器: docker stop $CONTAINER_NAME && docker rm $CONTAINER_NAME"
    echo ""
    echo "进入容器执行 SQL："
    echo "  docker exec -it $CONTAINER_NAME /opt/mssql-tools/bin/sqlcmd -S localhost -U SA -P '你的密码'"
    echo ""
    
    print_info "提示："
    echo "  1. 请妥善保管 SA 密码"
    echo "  2. 建议修改默认端口以提高安全性"
    echo "  3. 定期备份数据库"
    echo "  4. 数据持久化目录: $DATA_DIR"
    echo ""
}

# 保存配置信息
save_configuration() {
    local config_file="${DATA_DIR}/install_info.txt"
    
    print_info "保存安装信息到: $config_file"
    
    cat > "$config_file" << EOF
SQL Server 2017 安装信息
====================
安装时间: $(date '+%Y-%m-%d %H:%M:%S')
容器名称: $CONTAINER_NAME
实例名称: $INSTANCE_NAME
端口映射: ${PORT}:1433
数据目录: $DATA_DIR
镜像版本: mcr.microsoft.com/mssql/server:2017-latest

连接信息:
$(if [ "$INSTANCE_NAME" = "MSSQLSERVER" ]; then
    echo "  服务器: localhost,${PORT}"
else
    echo "  服务器: localhost,${PORT}\\${INSTANCE_NAME}"
fi)
  用户名: sa
  密码: [已加密保存]
$(if [ -n "$CPU_LIMIT" ]; then echo "  CPU 限制: $CPU_LIMIT 核"; fi)
$(if [ -n "$MEMORY_LIMIT" ]; then echo "  内存限制: $MEMORY_LIMIT"; fi)

Docker 命令:
  启动: docker start $CONTAINER_NAME
  停止: docker stop $CONTAINER_NAME
  重启: docker restart $CONTAINER_NAME
  日志: docker logs -f $CONTAINER_NAME
EOF
    
    chmod 600 "$config_file"
    print_success "安装信息已保存"
}

# 主函数
main() {
    print_header
    check_root
    check_docker
    get_configuration
    
    echo ""
    print_info "开始安装 SQL Server 2017..."
    echo ""
    
    pull_image
    start_container
    wait_for_sqlserver
    save_configuration
    
    show_completion_info
    
    print_success "安装脚本执行完毕！"
}

# 错误处理
trap 'print_error "脚本执行过程中发生错误"; exit 1' ERR

# 执行主函数
main
