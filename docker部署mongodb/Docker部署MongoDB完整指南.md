# Docker 部署 MongoDB 完整指南

## 目录
- [简介](#简介)
- [前提条件](#前提条件)
- [快速开始](#快速开始)
- [部署方式](#部署方式)
  - [方式一：使用 Docker 命令](#方式一使用-docker-命令)
  - [方式二：使用 Docker Compose](#方式二使用-docker-compose)
- [配置说明](#配置说明)
- [数据持久化](#数据持久化)
- [安全配置](#安全配置)
- [备份与恢复](#备份与恢复)
- [常用操作](#常用操作)
- [故障排查](#故障排查)

---

## 简介

MongoDB 是一个流行的 NoSQL 文档数据库。本文档详细介绍如何使用 Docker 快速部署 MongoDB 实例，包括单机部署和生产环境的最佳实践。

## 前提条件

- 已安装 Docker（版本 20.10 或更高）
- 已安装 Docker Compose（可选，用于编排）
- 基本的 Docker 和 MongoDB 知识

验证 Docker 安装：
```bash
docker --version
docker-compose --version
```

---

## 快速开始

最简单的方式启动 MongoDB：

```bash
docker run -d --name mongodb -p 27017:27017 mongo:latest
```

连接到 MongoDB：
```bash
docker exec -it mongodb mongosh
```

---

## 部署方式

### 方式一：使用 Docker 命令

#### 1. 基础部署（无认证）

```bash
docker run -d \
  --name mongodb \
  -p 27017:27017 \
  -v mongodb_data:/data/db \
  mongo:7.0
```

**参数说明：**
- `-d`: 后台运行
- `--name mongodb`: 容器名称
- `-p 27017:27017`: 端口映射（宿主机:容器）
- `-v mongodb_data:/data/db`: 数据卷挂载
- `mongo:7.0`: 使用 MongoDB 7.0 镜像

#### 2. 启用认证部署（推荐生产环境）

```bash
docker run -d \
  --name mongodb \
  -p 27017:27017 \
  -v mongodb_data:/data/db \
  -v mongodb_config:/data/configdb \
  -e MONGO_INITDB_ROOT_USERNAME=admin \
  -e MONGO_INITDB_ROOT_PASSWORD=your_secure_password \
  mongo:7.0
```

**环境变量说明：**
- `MONGO_INITDB_ROOT_USERNAME`: 管理员用户名
- `MONGO_INITDB_ROOT_PASSWORD`: 管理员密码

#### 3. 指定数据库和用户

```bash
docker run -d \
  --name mongodb \
  -p 27017:27017 \
  -v mongodb_data:/data/db \
  -e MONGO_INITDB_ROOT_USERNAME=admin \
  -e MONGO_INITDB_ROOT_PASSWORD=admin_password \
  -e MONGO_INITDB_DATABASE=myapp \
  mongo:7.0
```

---

### 方式二：使用 Docker Compose

创建 `docker-compose.yml` 文件：

#### 1. 基础配置

```yaml
version: '3.8'

services:
  mongodb:
    image: mongo:7.0
    container_name: mongodb
    restart: always
    ports:
      - "27017:27017"
    volumes:
      - mongodb_data:/data/db
      - mongodb_config:/data/configdb
    environment:
      MONGO_INITDB_ROOT_USERNAME: admin
      MONGO_INITDB_ROOT_PASSWORD: secure_password_123

volumes:
  mongodb_data:
  mongodb_config:
```

启动服务：
```bash
docker-compose up -d
```

停止服务：
```bash
docker-compose down
```

#### 2. 高级配置（包含初始化脚本）

```yaml
version: '3.8'

services:
  mongodb:
    image: mongo:7.0
    container_name: mongodb
    restart: always
    ports:
      - "27017:27017"
    volumes:
      - mongodb_data:/data/db
      - mongodb_config:/data/configdb
      - ./mongo-init.js:/docker-entrypoint-initdb.d/mongo-init.js:ro
      - ./mongod.conf:/etc/mongod.conf:ro
    environment:
      MONGO_INITDB_ROOT_USERNAME: admin
      MONGO_INITDB_ROOT_PASSWORD: ${MONGO_PASSWORD}
      MONGO_INITDB_DATABASE: myapp
    command: ["--config", "/etc/mongod.conf"]
    networks:
      - mongodb_network
    healthcheck:
      test: echo 'db.runCommand("ping").ok' | mongosh localhost:27017/test --quiet
      interval: 10s
      timeout: 5s
      retries: 5

  mongo-express:
    image: mongo-express:latest
    container_name: mongo-express
    restart: always
    ports:
      - "8081:8081"
    environment:
      ME_CONFIG_MONGODB_ADMINUSERNAME: admin
      ME_CONFIG_MONGODB_ADMINPASSWORD: ${MONGO_PASSWORD}
      ME_CONFIG_MONGODB_URL: mongodb://admin:${MONGO_PASSWORD}@mongodb:27017/
      ME_CONFIG_BASICAUTH_USERNAME: webadmin
      ME_CONFIG_BASICAUTH_PASSWORD: ${WEB_PASSWORD}
    depends_on:
      - mongodb
    networks:
      - mongodb_network

volumes:
  mongodb_data:
    driver: local
  mongodb_config:
    driver: local

networks:
  mongodb_network:
    driver: bridge
```

创建 `.env` 文件存储敏感信息：
```env
MONGO_PASSWORD=your_mongo_password
WEB_PASSWORD=your_web_password
```

---

## 配置说明

### MongoDB 配置文件示例 (`mongod.conf`)

```yaml
# mongod.conf
storage:
  dbPath: /data/db
  journal:
    enabled: true
  wiredTiger:
    engineConfig:
      cacheSizeGB: 1

systemLog:
  destination: file
  logAppend: true
  path: /var/log/mongodb/mongod.log
  verbosity: 1

net:
  port: 27017
  bindIp: 0.0.0.0

security:
  authorization: enabled

operationProfiling:
  mode: slowOp
  slowOpThresholdMs: 100
```

### 初始化脚本示例 (`mongo-init.js`)

```javascript
// mongo-init.js
// 在 myapp 数据库中创建用户
db = db.getSiblingDB('myapp');

db.createUser({
  user: 'appuser',
  pwd: 'apppassword',
  roles: [
    {
      role: 'readWrite',
      db: 'myapp'
    }
  ]
});

// 创建集合和索引
db.createCollection('users');
db.users.createIndex({ email: 1 }, { unique: true });
db.users.createIndex({ createdAt: 1 });

// 插入初始数据
db.users.insertOne({
  name: 'Admin User',
  email: 'admin@example.com',
  role: 'admin',
  createdAt: new Date()
});

print('Database initialization completed!');
```

---

## 数据持久化

### 1. 使用命名卷（推荐）

```bash
docker volume create mongodb_data
docker run -d --name mongodb -v mongodb_data:/data/db mongo:7.0
```

查看卷信息：
```bash
docker volume inspect mongodb_data
```

### 2. 使用绑定挂载

Windows:
```bash
docker run -d --name mongodb -v E:\data\mongodb:/data/db mongo:7.0
```

Linux/Mac:
```bash
docker run -d --name mongodb -v /opt/mongodb/data:/data/db mongo:7.0
```

### 3. 数据备份

备份数据卷：
```bash
docker run --rm -v mongodb_data:/data -v E:\backup:/backup ubuntu tar czf /backup/mongodb-backup.tar.gz /data
```

---

## 安全配置

### 1. 创建自定义用户

连接到 MongoDB：
```bash
docker exec -it mongodb mongosh -u admin -p
```

创建数据库用户：
```javascript
use myapp;
db.createUser({
  user: "myappuser",
  pwd: "secure_password",
  roles: [
    { role: "readWrite", db: "myapp" }
  ]
});
```

### 2. 启用 SSL/TLS

生成证书（示例）：
```bash
openssl req -newkey rsa:2048 -new -x509 -days 365 -nodes -out mongodb-cert.crt -keyout mongodb-cert.key
cat mongodb-cert.key mongodb-cert.crt > mongodb.pem
```

在 docker-compose.yml 中添加：
```yaml
services:
  mongodb:
    volumes:
      - ./mongodb.pem:/etc/ssl/mongodb.pem:ro
    command: >
      --tlsMode requireTLS
      --tlsCertificateKeyFile /etc/ssl/mongodb.pem
```

### 3. 网络隔离

使用自定义网络：
```bash
docker network create mongodb_net
docker run -d --name mongodb --network mongodb_net mongo:7.0
```

---

## 备份与恢复

### 1. 使用 mongodump/mongorestore

**备份所有数据库：**
```bash
docker exec mongodb mongodump --username admin --password your_password --authenticationDatabase admin --out /backup
docker cp mongodb:/backup ./mongodb-backup
```

**备份特定数据库：**
```bash
docker exec mongodb mongodump --username admin --password your_password --authenticationDatabase admin --db myapp --out /backup
```

**恢复数据：**
```bash
docker cp ./mongodb-backup mongodb:/backup
docker exec mongodb mongorestore --username admin --password your_password --authenticationDatabase admin /backup
```

### 2. 自动化备份脚本

创建 `backup.sh`:
```bash
#!/bin/bash
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="./backups"
CONTAINER_NAME="mongodb"

mkdir -p $BACKUP_DIR

docker exec $CONTAINER_NAME mongodump \
  --username admin \
  --password your_password \
  --authenticationDatabase admin \
  --out /backup/$TIMESTAMP

docker cp $CONTAINER_NAME:/backup/$TIMESTAMP $BACKUP_DIR/

# 保留最近7天的备份
find $BACKUP_DIR -type d -mtime +7 -exec rm -rf {} +

echo "Backup completed: $BACKUP_DIR/$TIMESTAMP"
```

Windows 批处理 `backup.bat`:
```batch
@echo off
set TIMESTAMP=%date:~0,4%%date:~5,2%%date:~8,2%_%time:~0,2%%time:~3,2%%time:~6,2%
set BACKUP_DIR=.\backups
set CONTAINER_NAME=mongodb

mkdir %BACKUP_DIR% 2>nul

docker exec %CONTAINER_NAME% mongodump --username admin --password your_password --authenticationDatabase admin --out /backup/%TIMESTAMP%

docker cp %CONTAINER_NAME%:/backup/%TIMESTAMP% %BACKUP_DIR%\

echo Backup completed: %BACKUP_DIR%\%TIMESTAMP%
```

---

## 常用操作

### 1. 查看日志

```bash
# 查看实时日志
docker logs -f mongodb

# 查看最近100行日志
docker logs --tail 100 mongodb
```

### 2. 进入容器

```bash
# 使用 mongosh
docker exec -it mongodb mongosh

# 使用 bash
docker exec -it mongodb bash
```

### 3. 查看容器状态

```bash
# 查看运行状态
docker ps -a | findstr mongodb

# 查看资源使用
docker stats mongodb
```

### 4. 重启容器

```bash
docker restart mongodb
```

### 5. 更新 MongoDB 版本

```bash
# 停止并删除旧容器
docker stop mongodb
docker rm mongodb

# 拉取新版本镜像
docker pull mongo:7.0

# 使用新镜像启动容器（数据卷保持不变）
docker run -d --name mongodb -v mongodb_data:/data/db mongo:7.0
```

### 6. 性能监控

```bash
# 进入 mongosh
docker exec -it mongodb mongosh -u admin -p

# 查看数据库统计
use myapp;
db.stats();

# 查看集合统计
db.users.stats();

# 查看当前操作
db.currentOp();

# 查看服务器状态
db.serverStatus();
```

---

## 故障排查

### 1. 容器无法启动

**检查日志：**
```bash
docker logs mongodb
```

**常见问题：**
- 端口被占用：更改映射端口 `-p 27018:27017`
- 数据目录权限问题：检查挂载目录权限
- 内存不足：调整 Docker 资源限制

### 2. 无法连接到 MongoDB

**检查容器状态：**
```bash
docker ps -a
```

**检查网络：**
```bash
docker inspect mongodb | findstr IPAddress
```

**测试连接：**
```bash
docker exec -it mongodb mongosh --eval "db.adminCommand('ping')"
```

### 3. 认证失败

确保使用正确的认证数据库：
```bash
mongosh "mongodb://admin:password@localhost:27017/?authSource=admin"
```

### 4. 性能问题

**检查资源使用：**
```bash
docker stats mongodb
```

**调整缓存大小（在 mongod.conf）：**
```yaml
storage:
  wiredTiger:
    engineConfig:
      cacheSizeGB: 2
```

### 5. 数据恢复

如果容器被删除但数据卷存在：
```bash
# 查看现有卷
docker volume ls

# 使用现有卷启动新容器
docker run -d --name mongodb-new -v mongodb_data:/data/db mongo:7.0
```

---

## 生产环境最佳实践

1. **始终启用认证**：不要在生产环境中运行无认证的 MongoDB
2. **使用强密码**：使用复杂的密码并妥善保管
3. **限制网络访问**：使用防火墙规则限制访问
4. **定期备份**：设置自动备份计划
5. **监控性能**：使用监控工具跟踪数据库性能
6. **更新版本**：定期更新到最新稳定版本
7. **资源限制**：为容器设置适当的 CPU 和内存限制
8. **日志管理**：配置日志轮转避免磁盘占满

```yaml
# 添加资源限制
services:
  mongodb:
    deploy:
      resources:
        limits:
          cpus: '2'
          memory: 4G
        reservations:
          cpus: '1'
          memory: 2G
```

---

## 参考资源

- [MongoDB 官方文档](https://docs.mongodb.com/)
- [Docker Hub - MongoDB](https://hub.docker.com/_/mongo)
- [MongoDB Docker 镜像官方文档](https://github.com/docker-library/docs/tree/master/mongo)

---

## 总结

本文档涵盖了使用 Docker 部署 MongoDB 的完整流程，从基础部署到生产环境配置。根据你的具体需求选择合适的部署方式，并遵循安全最佳实践确保数据安全。

如有问题，请参考故障排查章节或查阅官方文档。
