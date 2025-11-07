#!/bin/bash

###############################################################################
# MongoDB Docker 自动化部署脚本 (Ubuntu)
# 功能：交互式安装 MongoDB 容器，支持自定义端口、密码和数据持久化
###############################################################################

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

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
    echo "║          MongoDB Docker 自动化部署脚本                     ║"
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

# 检查 Docker 是否已安装
check_docker() {
    print_info "检查 Docker 安装状态..."
    
    if ! command -v docker &> /dev/null; then
        print_error "Docker 未安装！"
        read -p "是否自动安装 Docker？(y/n): " install_docker
        if [ "$install_docker" = "y" ] || [ "$install_docker" = "Y" ]; then
            install_docker_engine
        else
            print_error "Docker 是必需的，脚本退出"
            exit 1
        fi
    else
        docker_version=$(docker --version)
        print_success "Docker 已安装: $docker_version"
    fi
    
    # 检查 Docker 服务是否运行
    if ! systemctl is-active --quiet docker; then
        print_warning "Docker 服务未运行，正在启动..."
        sudo systemctl start docker
        sudo systemctl enable docker
        print_success "Docker 服务已启动"
    fi
}

# 安装 Docker
install_docker_engine() {
    print_info "开始安装 Docker..."
    
    # 更新包索引
    sudo apt-get update
    
    # 安装依赖
    sudo apt-get install -y \
        ca-certificates \
        curl \
        gnupg \
        lsb-release
    
    # 添加 Docker 官方 GPG 密钥
    sudo mkdir -p /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    
    # 设置 Docker 仓库
    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
      $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
    
    # 安装 Docker Engine
    sudo apt-get update
    sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
    
    # 启动 Docker 服务
    sudo systemctl start docker
    sudo systemctl enable docker
    
    print_success "Docker 安装完成！"
}

# 获取用户输入
get_user_input() {
    print_info "请配置 MongoDB 部署参数"
    echo ""
    
    # 容器名称
    read -p "请输入容器名称 [默认: mongodb]: " CONTAINER_NAME
    CONTAINER_NAME=${CONTAINER_NAME:-mongodb}
    
    # 检查容器名称是否已存在
    if docker ps -a --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
        print_error "容器名称 '$CONTAINER_NAME' 已存在！"
        read -p "是否删除现有容器并重新部署？(y/n): " remove_existing
        if [ "$remove_existing" = "y" ] || [ "$remove_existing" = "Y" ]; then
            print_info "停止并删除现有容器..."
            docker stop "$CONTAINER_NAME" 2>/dev/null || true
            docker rm "$CONTAINER_NAME" 2>/dev/null || true
            print_success "现有容器已删除"
        else
            print_error "脚本已取消"
            exit 1
        fi
    fi
    
    # MongoDB 版本（固定使用 4.4）
    MONGO_VERSION="4.4"
    print_info "MongoDB 版本: $MONGO_VERSION"
    
    # 端口配置
    echo ""
    read -p "请输入 MongoDB 端口 [默认: 27017]: " MONGO_PORT
    MONGO_PORT=${MONGO_PORT:-27017}
    
    # 验证端口是否被占用
    if netstat -tuln 2>/dev/null | grep -q ":$MONGO_PORT "; then
        print_warning "端口 $MONGO_PORT 可能已被占用"
        read -p "是否继续使用此端口？(y/n): " port_continue
        if [ "$port_continue" != "y" ] && [ "$port_continue" != "Y" ]; then
            print_error "请重新运行脚本并选择其他端口"
            exit 1
        fi
    fi
    
    # 数据持久化配置（使用主机目录绑定挂载）
    echo ""
    print_info "数据持久化配置"
    DEFAULT_DATA_DIR="/usr/mongodb/${CONTAINER_NAME}"
    read -p "请输入数据存储目录的完整路径 [默认: $DEFAULT_DATA_DIR]: " DATA_DIR
    DATA_DIR=${DATA_DIR:-$DEFAULT_DATA_DIR}
    
    # 创建目录
    if [ ! -d "$DATA_DIR" ]; then
        print_info "创建数据目录: $DATA_DIR"
        sudo mkdir -p "$DATA_DIR"
    fi
    
    # 设置权限 (MongoDB 容器使用 UID 999)
    sudo chown -R 999:999 "$DATA_DIR"
    VOLUME_MOUNT="$DATA_DIR:/data/db"
    print_info "数据目录: $DATA_DIR"
    
    # 密码配置
    echo ""
    read -p "是否启用认证(设置管理员密码)？(y/n) [默认: y]: " enable_auth
    enable_auth=${enable_auth:-y}
    
    USE_AUTH=false
    if [ "$enable_auth" = "y" ] || [ "$enable_auth" = "Y" ]; then
        USE_AUTH=true
        read -p "请输入管理员用户名 [默认: admin]: " MONGO_USER
        MONGO_USER=${MONGO_USER:-admin}
        
        while true; do
            read -sp "请输入管理员密码: " MONGO_PASSWORD
            echo ""
            if [ -z "$MONGO_PASSWORD" ]; then
                print_error "密码不能为空！"
                continue
            fi
            read -sp "请再次输入密码: " MONGO_PASSWORD_CONFIRM
            echo ""
            if [ "$MONGO_PASSWORD" = "$MONGO_PASSWORD_CONFIRM" ]; then
                break
            else
                print_error "两次输入的密码不一致，请重新输入！"
            fi
        done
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
    echo "MongoDB 版本: $MONGO_VERSION"
    echo "访问端口: $MONGO_PORT"
    echo "数据目录: $DATA_DIR"
    if [ "$USE_AUTH" = true ]; then
        echo "认证: 已启用"
        echo "管理员用户: $MONGO_USER"
        echo "管理员密码: ********"
    else
        echo "认证: 未启用"
    fi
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
    read -p "确认以上配置并开始部署？(y/n): " confirm
    if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
        print_error "部署已取消"
        exit 0
    fi
}

# 拉取 MongoDB 镜像
pull_mongodb_image() {
    print_info "检查 MongoDB $MONGO_VERSION 镜像..."
    
    # 检查镜像是否已存在
    if docker images | grep -q "^mongo.*$MONGO_VERSION"; then
        print_success "MongoDB $MONGO_VERSION 镜像已存在，跳过拉取"
    else
        print_info "拉取 MongoDB $MONGO_VERSION 镜像..."
        docker pull mongo:$MONGO_VERSION
        print_success "镜像拉取完成"
    fi
}

# 部署 MongoDB
deploy_mongodb() {
    print_info "开始部署 MongoDB 容器..."
    
    # 构建 docker run 命令
    DOCKER_CMD="docker run -d \
        --name $CONTAINER_NAME \
        --restart unless-stopped \
        -p $MONGO_PORT:27017 \
        -v $VOLUME_MOUNT"
    
    # 添加资源限制参数
    if [ -n "$CPU_CONFIG" ]; then
        DOCKER_CMD="$DOCKER_CMD $CPU_CONFIG"
    fi
    
    if [ -n "$MEMORY_CONFIG" ]; then
        DOCKER_CMD="$DOCKER_CMD $MEMORY_CONFIG"
    fi
    
    if [ "$USE_AUTH" = true ]; then
        DOCKER_CMD="$DOCKER_CMD \
        -e MONGO_INITDB_ROOT_USERNAME=$MONGO_USER \
        -e MONGO_INITDB_ROOT_PASSWORD=$MONGO_PASSWORD"
    fi
    
    DOCKER_CMD="$DOCKER_CMD mongo:$MONGO_VERSION"
    
    # 执行部署
    eval $DOCKER_CMD
    
    # 等待容器启动
    print_info "等待 MongoDB 容器启动..."
    sleep 5
    
    # 检查容器状态
    if docker ps | grep -q "$CONTAINER_NAME"; then
        print_success "MongoDB 容器部署成功！"
    else
        print_error "容器部署失败，请检查日志"
        docker logs "$CONTAINER_NAME"
        exit 1
    fi
}

# 测试连接
test_connection() {
    print_info "测试 MongoDB 连接..."
    
    if [ "$USE_AUTH" = true ]; then
        docker exec -it $CONTAINER_NAME mongosh \
            --username "$MONGO_USER" \
            --password "$MONGO_PASSWORD" \
            --authenticationDatabase admin \
            --eval "db.adminCommand('ping')" > /dev/null 2>&1
    else
        docker exec -it $CONTAINER_NAME mongosh \
            --eval "db.adminCommand('ping')" > /dev/null 2>&1
    fi
    
    if [ $? -eq 0 ]; then
        print_success "MongoDB 连接测试成功！"
    else
        print_warning "连接测试失败，但容器正在运行。可能需要等待初始化完成。"
    fi
}

# 显示部署信息
show_deployment_info() {
    echo ""
    print_success "=========================================="
    print_success "  MongoDB 部署完成！"
    print_success "=========================================="
    echo ""
    echo "容器名称: $CONTAINER_NAME"
    echo "MongoDB 版本: $MONGO_VERSION"
    echo "访问地址: localhost:$MONGO_PORT"
    if [ -n "$CPU_LIMIT" ]; then
        echo "CPU 限制: $CPU_LIMIT 核"
    fi
    if [ -n "$MEMORY_LIMIT" ]; then
        echo "内存限制: $MEMORY_LIMIT"
    fi
    echo ""
    
    if [ "$USE_AUTH" = true ]; then
        echo "认证信息："
        echo "  用户名: $MONGO_USER"
        echo "  密码: $MONGO_PASSWORD"
        echo ""
        echo "连接字符串："
        echo "  mongodb://$MONGO_USER:$MONGO_PASSWORD@localhost:$MONGO_PORT/?authSource=admin"
        echo ""
        echo "Shell 连接命令："
        echo "  docker exec -it $CONTAINER_NAME mongosh -u $MONGO_USER -p $MONGO_PASSWORD --authenticationDatabase admin"
    else
        print_warning "未启用认证，建议仅在开发环境使用！"
        echo ""
        echo "连接字符串："
        echo "  mongodb://localhost:$MONGO_PORT/"
        echo ""
        echo "Shell 连接命令："
        echo "  docker exec -it $CONTAINER_NAME mongosh"
    fi
    
    echo ""
    echo "常用命令："
    echo "  查看日志:   docker logs $CONTAINER_NAME"
    echo "  查看状态:   docker ps | grep $CONTAINER_NAME"
    echo "  停止容器:   docker stop $CONTAINER_NAME"
    echo "  启动容器:   docker start $CONTAINER_NAME"
    echo "  重启容器:   docker restart $CONTAINER_NAME"
    echo "  删除容器:   docker rm -f $CONTAINER_NAME"
    echo "  数据目录:   $DATA_DIR"
    
    echo ""
    
    # 保存配置到文件
    CONFIG_FILE="/tmp/mongodb_${CONTAINER_NAME}_config.txt"
    cat > "$CONFIG_FILE" << EOF
MongoDB 部署配置
================
部署时间: $(date '+%Y-%m-%d %H:%M:%S')
容器名称: $CONTAINER_NAME
MongoDB 版本: $MONGO_VERSION
访问端口: $MONGO_PORT
认证启用: $USE_AUTH
$(if [ "$USE_AUTH" = true ]; then echo "管理员用户: $MONGO_USER"; fi)
数据持久化: $VOLUME_MOUNT
$(if [ -n "$CPU_LIMIT" ]; then echo "CPU 限制: $CPU_LIMIT 核"; fi)
$(if [ -n "$MEMORY_LIMIT" ]; then echo "内存限制: $MEMORY_LIMIT"; fi)

连接字符串:
$(if [ "$USE_AUTH" = true ]; then 
    echo "mongodb://$MONGO_USER:$MONGO_PASSWORD@localhost:$MONGO_PORT/?authSource=admin"
else
    echo "mongodb://localhost:$MONGO_PORT/"
fi)
EOF
    
    print_info "配置信息已保存到: $CONFIG_FILE"
}

# 主函数
main() {
    print_header
    check_root
    check_docker
    get_user_input
    pull_mongodb_image
    deploy_mongodb
    test_connection
    show_deployment_info
    
    echo ""
    print_success "部署脚本执行完毕！"
}

# 错误处理
trap 'print_error "脚本执行过程中发生错误"; exit 1' ERR

# 执行主函数
main
