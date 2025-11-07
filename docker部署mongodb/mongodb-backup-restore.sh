#!/bin/bash

###############################################################################
# MongoDB 备份还原脚本
# 功能：从 A 服务器备份数据并还原到 B 服务器
###############################################################################

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 备份目录
BACKUP_DIR="/usr/dump"
TIMESTAMP=$(date '+%Y%m%d_%H%M%S')
BACKUP_PATH="${BACKUP_DIR}/mongodb_backup_${TIMESTAMP}"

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
    echo "║          MongoDB 备份还原脚本                              ║"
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

# 检查必要工具
check_dependencies() {
    print_info "检查必要工具..."
    
    local missing_tools=()
    
    # 检查 mongodump
    if ! command -v mongodump &> /dev/null; then
        missing_tools+=("mongodb-database-tools (mongodump)")
    fi
    
    # 检查 mongorestore
    if ! command -v mongorestore &> /dev/null; then
        missing_tools+=("mongodb-database-tools (mongorestore)")
    fi
    
    if [ ${#missing_tools[@]} -gt 0 ]; then
        print_error "缺少必要工具: ${missing_tools[*]}"
        echo ""
        print_info "安装方法："
        echo "  Ubuntu/Debian:"
        echo "    wget https://fastdl.mongodb.org/tools/db/mongodb-database-tools-ubuntu2004-x86_64-100.9.4.deb"
        echo "    sudo dpkg -i mongodb-database-tools-ubuntu2004-x86_64-100.9.4.deb"
        echo ""
        echo "  或使用 apt:"
        echo "    sudo apt-get install mongodb-database-tools"
        echo ""
        read -p "是否现在安装？(y/n): " install_tools
        if [ "$install_tools" = "y" ] || [ "$install_tools" = "Y" ]; then
            install_mongodb_tools
        else
            exit 1
        fi
    else
        print_success "所有必要工具已安装"
    fi
}

# 安装 MongoDB 工具
install_mongodb_tools() {
    print_info "开始安装 MongoDB Database Tools..."
    
    # 更新包列表
    sudo apt-get update
    
    # 尝试从官方仓库安装
    if sudo apt-get install -y mongodb-database-tools 2>/dev/null; then
        print_success "MongoDB Database Tools 安装完成"
    else
        print_info "从官方仓库下载安装..."
        # 下载并安装 deb 包
        cd /tmp
        wget -q https://fastdl.mongodb.org/tools/db/mongodb-database-tools-ubuntu2004-x86_64-100.9.4.deb
        sudo dpkg -i mongodb-database-tools-ubuntu2004-x86_64-100.9.4.deb
        rm -f mongodb-database-tools-ubuntu2004-x86_64-100.9.4.deb
        print_success "MongoDB Database Tools 安装完成"
    fi
}

# 获取服务器连接信息
get_connection_info() {
    print_info "请配置 MongoDB 连接信息"
    echo ""
    
    # A 服务器（源服务器）
    echo -e "${GREEN}=== A 服务器（源服务器 - 备份来源） ===${NC}"
    read -p "请输入 A 服务器地址 [默认: localhost]: " SOURCE_HOST
    SOURCE_HOST=${SOURCE_HOST:-localhost}
    
    read -p "请输入 A 服务器端口 [默认: 27017]: " SOURCE_PORT
    SOURCE_PORT=${SOURCE_PORT:-27017}
    
    read -p "A 服务器是否需要认证？(y/n) [默认: y]: " source_auth
    source_auth=${source_auth:-y}
    
    if [ "$source_auth" = "y" ] || [ "$source_auth" = "Y" ]; then
        SOURCE_AUTH=true
        read -p "请输入 A 服务器用户名 [默认: admin]: " SOURCE_USER
        SOURCE_USER=${SOURCE_USER:-admin}
        
        read -sp "请输入 A 服务器密码: " SOURCE_PASSWORD
        echo ""
        
        read -p "请输入认证数据库 [默认: admin]: " SOURCE_AUTH_DB
        SOURCE_AUTH_DB=${SOURCE_AUTH_DB:-admin}
    else
        SOURCE_AUTH=false
    fi
    
    # 选择要备份的数据库
    echo ""
    read -p "是否备份所有数据库？(y/n) [默认: y]: " backup_all
    backup_all=${backup_all:-y}
    
    if [ "$backup_all" != "y" ] && [ "$backup_all" != "Y" ]; then
        read -p "请输入要备份的数据库名称（多个数据库用空格分隔）: " SOURCE_DBS
        BACKUP_ALL=false
    else
        BACKUP_ALL=true
    fi
    
    echo ""
    echo -e "${GREEN}=== B 服务器（目标服务器 - 还原目标） ===${NC}"
    read -p "请输入 B 服务器地址 [默认: localhost]: " TARGET_HOST
    TARGET_HOST=${TARGET_HOST:-localhost}
    
    read -p "请输入 B 服务器端口 [默认: 27017]: " TARGET_PORT
    TARGET_PORT=${TARGET_PORT:-27017}
    
    read -p "B 服务器是否需要认证？(y/n) [默认: y]: " target_auth
    target_auth=${target_auth:-y}
    
    if [ "$target_auth" = "y" ] || [ "$target_auth" = "Y" ]; then
        TARGET_AUTH=true
        read -p "请输入 B 服务器用户名 [默认: admin]: " TARGET_USER
        TARGET_USER=${TARGET_USER:-admin}
        
        read -sp "请输入 B 服务器密码: " TARGET_PASSWORD
        echo ""
        
        read -p "请输入认证数据库 [默认: admin]: " TARGET_AUTH_DB
        TARGET_AUTH_DB=${TARGET_AUTH_DB:-admin}
    else
        TARGET_AUTH=false
    fi
    
    # 还原选项
    echo ""
    read -p "还原前是否删除 B 服务器现有数据？(y/n) [默认: n]: " drop_existing
    drop_existing=${drop_existing:-n}
    
    if [ "$drop_existing" = "y" ] || [ "$drop_existing" = "Y" ]; then
        DROP_EXISTING=true
        print_warning "警告：还原时将删除 B 服务器的现有数据！"
    else
        DROP_EXISTING=false
    fi
    
    # 配置确认
    echo ""
    print_info "=== 配置信息确认 ==="
    echo "源服务器 (A)："
    echo "  地址: ${SOURCE_HOST}:${SOURCE_PORT}"
    if [ "$SOURCE_AUTH" = true ]; then
        echo "  认证: 已启用"
        echo "  用户名: $SOURCE_USER"
        echo "  密码: ********"
    else
        echo "  认证: 未启用"
    fi
    if [ "$BACKUP_ALL" = true ]; then
        echo "  备份范围: 所有数据库"
    else
        echo "  备份数据库: $SOURCE_DBS"
    fi
    
    echo ""
    echo "目标服务器 (B)："
    echo "  地址: ${TARGET_HOST}:${TARGET_PORT}"
    if [ "$TARGET_AUTH" = true ]; then
        echo "  认证: 已启用"
        echo "  用户名: $TARGET_USER"
        echo "  密码: ********"
    else
        echo "  认证: 未启用"
    fi
    echo "  删除现有数据: $([ "$DROP_EXISTING" = true ] && echo "是" || echo "否")"
    
    echo ""
    echo "备份目录: $BACKUP_PATH"
    echo ""
    
    read -p "确认以上配置并开始备份还原？(y/n): " confirm
    if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
        print_error "操作已取消"
        exit 0
    fi
}

# 测试源服务器连接
test_source_connection() {
    print_info "测试源服务器 (A) 连接..."
    
    local test_cmd="mongosh --host $SOURCE_HOST --port $SOURCE_PORT"
    
    if [ "$SOURCE_AUTH" = true ]; then
        test_cmd="$test_cmd --username $SOURCE_USER --password $SOURCE_PASSWORD --authenticationDatabase $SOURCE_AUTH_DB"
    fi
    
    test_cmd="$test_cmd --eval 'db.adminCommand({ping: 1})' --quiet"
    
    if eval $test_cmd &> /dev/null; then
        print_success "源服务器连接成功"
        return 0
    else
        print_error "源服务器连接失败，请检查连接信息"
        return 1
    fi
}

# 测试目标服务器连接
test_target_connection() {
    print_info "测试目标服务器 (B) 连接..."
    
    local test_cmd="mongosh --host $TARGET_HOST --port $TARGET_PORT"
    
    if [ "$TARGET_AUTH" = true ]; then
        test_cmd="$test_cmd --username $TARGET_USER --password $TARGET_PASSWORD --authenticationDatabase $TARGET_AUTH_DB"
    fi
    
    test_cmd="$test_cmd --eval 'db.adminCommand({ping: 1})' --quiet"
    
    if eval $test_cmd &> /dev/null; then
        print_success "目标服务器连接成功"
        return 0
    else
        print_error "目标服务器连接失败，请检查连接信息"
        return 1
    fi
}

# 执行备份
backup_mongodb() {
    print_info "开始从 A 服务器备份数据..."
    
    # 创建备份目录
    if [ ! -d "$BACKUP_DIR" ]; then
        print_info "创建备份目录: $BACKUP_DIR"
        sudo mkdir -p "$BACKUP_DIR"
    fi
    
    mkdir -p "$BACKUP_PATH"
    
    # 构建 mongodump 命令
    local dump_cmd="mongodump --host=$SOURCE_HOST --port=$SOURCE_PORT"
    
    if [ "$SOURCE_AUTH" = true ]; then
        dump_cmd="$dump_cmd --username=$SOURCE_USER --password=$SOURCE_PASSWORD --authenticationDatabase=$SOURCE_AUTH_DB"
    fi
    
    if [ "$BACKUP_ALL" = true ]; then
        dump_cmd="$dump_cmd --out=$BACKUP_PATH"
    else
        # 备份指定数据库
        for db in $SOURCE_DBS; do
            print_info "备份数据库: $db"
            local db_dump_cmd="$dump_cmd --db=$db --out=$BACKUP_PATH"
            if ! eval $db_dump_cmd; then
                print_error "备份数据库 $db 失败"
                return 1
            fi
        done
        print_success "所有指定数据库备份完成"
        return 0
    fi
    
    # 执行备份
    if eval $dump_cmd; then
        print_success "备份完成！"
        print_info "备份文件位置: $BACKUP_PATH"
        
        # 显示备份大小
        local backup_size=$(du -sh "$BACKUP_PATH" | cut -f1)
        print_info "备份大小: $backup_size"
        
        return 0
    else
        print_error "备份失败"
        return 1
    fi
}

# 执行还原
restore_mongodb() {
    print_info "开始还原数据到 B 服务器..."
    
    # 检查备份目录是否存在
    if [ ! -d "$BACKUP_PATH" ]; then
        print_error "备份目录不存在: $BACKUP_PATH"
        return 1
    fi
    
    # 构建 mongorestore 命令
    local restore_cmd="mongorestore --host=$TARGET_HOST --port=$TARGET_PORT"
    
    if [ "$TARGET_AUTH" = true ]; then
        restore_cmd="$restore_cmd --username=$TARGET_USER --password=$TARGET_PASSWORD --authenticationDatabase=$TARGET_AUTH_DB"
    fi
    
    if [ "$DROP_EXISTING" = true ]; then
        restore_cmd="$restore_cmd --drop"
        print_warning "将删除目标服务器现有数据..."
    fi
    
    restore_cmd="$restore_cmd $BACKUP_PATH"
    
    # 执行还原
    if eval $restore_cmd; then
        print_success "还原完成！"
        return 0
    else
        print_error "还原失败"
        return 1
    fi
}

# 清理备份文件
cleanup_backup() {
    echo ""
    read -p "是否删除本地备份文件？(y/n) [默认: n]: " cleanup
    cleanup=${cleanup:-n}
    
    if [ "$cleanup" = "y" ] || [ "$cleanup" = "Y" ]; then
        print_info "删除备份文件..."
        rm -rf "$BACKUP_PATH"
        print_success "备份文件已删除"
    else
        print_info "备份文件保留在: $BACKUP_PATH"
    fi
}

# 显示完成信息
show_completion_info() {
    echo ""
    print_success "=========================================="
    print_success "  备份还原操作完成！"
    print_success "=========================================="
    echo ""
    echo "操作摘要："
    echo "  源服务器: ${SOURCE_HOST}:${SOURCE_PORT}"
    echo "  目标服务器: ${TARGET_HOST}:${TARGET_PORT}"
    echo "  备份时间: $TIMESTAMP"
    if [ -d "$BACKUP_PATH" ]; then
        echo "  备份位置: $BACKUP_PATH"
        local backup_size=$(du -sh "$BACKUP_PATH" 2>/dev/null | cut -f1)
        echo "  备份大小: $backup_size"
    fi
    echo ""
    
    print_info "提示：建议验证目标服务器数据完整性"
}

# 主函数
main() {
    print_header
    check_root
    check_dependencies
    get_connection_info
    
    echo ""
    print_info "步骤 1/2: 备份数据"
    backup_mongodb || exit 1
    
    echo ""
    print_info "步骤 2/2: 还原数据"
    restore_mongodb || exit 1
    
    echo ""
    print_info "清理"
    cleanup_backup
    
    show_completion_info
    
    echo ""
    print_success "脚本执行完毕！"
}

# 错误处理
trap 'print_error "脚本执行过程中发生错误，操作已终止"; exit 1' ERR

# 执行主函数
main
