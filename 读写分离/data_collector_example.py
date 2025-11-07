"""
SQL Server 读写分离数据采集示例程序

功能说明：
1. 连接主节点：用于写操作（保存采集结果、日志等）
2. 连接副节点：用于读操作（读取采集配置、历史数据等）
3. 实现自动重连机制
4. 实现连接池管理

使用场景：
- 从副节点读取需要采集的设备配置
- 采集实时数据
- 将采集结果写入主节点
- 从副节点查询历史数据进行分析

依赖安装：
pip install pyodbc sqlalchemy pandas

作者：AI助手
日期：2025-11-03
"""

import pyodbc
import time
import logging
from datetime import datetime
from typing import List, Dict, Any, Optional
from functools import wraps
import pandas as pd

# 配置日志
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)


class DatabaseConfig:
    """数据库配置类"""
    
    # 主节点配置（用于写操作）
    PRIMARY_HOST = "192.168.1.10"
    PRIMARY_PORT = 1433
    
    # 副节点配置（用于读操作）
    SECONDARY_HOST = "192.168.1.11"
    SECONDARY_PORT = 1433
    
    # 通用配置
    DATABASE = "TestDB"
    USERNAME = "sa"
    PASSWORD = "YourStrong@Passw0rd"
    DRIVER = "{ODBC Driver 17 for SQL Server}"
    
    # 连接超时配置
    CONNECTION_TIMEOUT = 30
    COMMAND_TIMEOUT = 60
    
    # 重试配置
    MAX_RETRIES = 3
    RETRY_DELAY = 5


def retry_on_failure(max_retries=3, delay=5):
    """
    装饰器：失败自动重试
    
    Args:
        max_retries: 最大重试次数
        delay: 重试延迟（秒）
    """
    def decorator(func):
        @wraps(func)
        def wrapper(*args, **kwargs):
            for attempt in range(max_retries):
                try:
                    return func(*args, **kwargs)
                except Exception as e:
                    if attempt < max_retries - 1:
                        logger.warning(
                            f"执行 {func.__name__} 失败 (尝试 {attempt + 1}/{max_retries}): {e}"
                        )
                        logger.info(f"等待 {delay} 秒后重试...")
                        time.sleep(delay)
                    else:
                        logger.error(f"达到最大重试次数，操作失败: {e}")
                        raise
        return wrapper
    return decorator


class SQLServerConnection:
    """SQL Server 连接管理类"""
    
    def __init__(self, use_secondary: bool = False):
        """
        初始化连接
        
        Args:
            use_secondary: True=连接副节点（只读），False=连接主节点（读写）
        """
        self.use_secondary = use_secondary
        self.connection = None
        self._connect()
    
    def _build_connection_string(self) -> str:
        """构建连接字符串"""
        host = DatabaseConfig.SECONDARY_HOST if self.use_secondary else DatabaseConfig.PRIMARY_HOST
        port = DatabaseConfig.SECONDARY_PORT if self.use_secondary else DatabaseConfig.PRIMARY_PORT
        
        conn_str = (
            f"DRIVER={DatabaseConfig.DRIVER};"
            f"SERVER={host},{port};"
            f"DATABASE={DatabaseConfig.DATABASE};"
            f"UID={DatabaseConfig.USERNAME};"
            f"PWD={DatabaseConfig.PASSWORD};"
            f"Connection Timeout={DatabaseConfig.CONNECTION_TIMEOUT};"
        )
        
        # 副节点连接添加只读意图
        if self.use_secondary:
            conn_str += "ApplicationIntent=ReadOnly;"
        
        return conn_str
    
    @retry_on_failure(max_retries=3, delay=5)
    def _connect(self):
        """建立数据库连接"""
        role = "副节点（只读）" if self.use_secondary else "主节点（读写）"
        logger.info(f"正在连接到 {role}...")
        
        conn_str = self._build_connection_string()
        self.connection = pyodbc.connect(conn_str)
        self.connection.timeout = DatabaseConfig.COMMAND_TIMEOUT
        
        logger.info(f"成功连接到 {role}")
    
    def execute_query(self, query: str, params: tuple = None) -> List[tuple]:
        """
        执行查询（SELECT）
        
        Args:
            query: SQL查询语句
            params: 查询参数
        
        Returns:
            查询结果列表
        """
        try:
            cursor = self.connection.cursor()
            if params:
                cursor.execute(query, params)
            else:
                cursor.execute(query)
            return cursor.fetchall()
        except Exception as e:
            logger.error(f"查询执行失败: {e}")
            raise
    
    def execute_non_query(self, query: str, params: tuple = None) -> int:
        """
        执行非查询操作（INSERT, UPDATE, DELETE）
        
        Args:
            query: SQL语句
            params: 参数
        
        Returns:
            影响的行数
        """
        if self.use_secondary:
            raise Exception("副节点连接不支持写操作")
        
        try:
            cursor = self.connection.cursor()
            if params:
                cursor.execute(query, params)
            else:
                cursor.execute(query)
            self.connection.commit()
            return cursor.rowcount
        except Exception as e:
            self.connection.rollback()
            logger.error(f"执行失败: {e}")
            raise
    
    def execute_many(self, query: str, params_list: List[tuple]) -> int:
        """
        批量执行操作
        
        Args:
            query: SQL语句
            params_list: 参数列表
        
        Returns:
            影响的行数
        """
        if self.use_secondary:
            raise Exception("副节点连接不支持写操作")
        
        try:
            cursor = self.connection.cursor()
            cursor.executemany(query, params_list)
            self.connection.commit()
            return cursor.rowcount
        except Exception as e:
            self.connection.rollback()
            logger.error(f"批量执行失败: {e}")
            raise
    
    def query_to_dataframe(self, query: str, params: tuple = None) -> pd.DataFrame:
        """
        查询结果转换为DataFrame
        
        Args:
            query: SQL查询语句
            params: 查询参数
        
        Returns:
            pandas DataFrame
        """
        try:
            if params:
                return pd.read_sql(query, self.connection, params=params)
            else:
                return pd.read_sql(query, self.connection)
        except Exception as e:
            logger.error(f"查询转DataFrame失败: {e}")
            raise
    
    def close(self):
        """关闭连接"""
        if self.connection:
            self.connection.close()
            logger.info("数据库连接已关闭")
    
    def __enter__(self):
        """上下文管理器：进入"""
        return self
    
    def __exit__(self, exc_type, exc_val, exc_tb):
        """上下文管理器：退出"""
        self.close()


class DataCollector:
    """数据采集器"""
    
    def __init__(self):
        """初始化采集器"""
        # 创建两个连接：主节点（写）和副节点（读）
        self.write_conn = SQLServerConnection(use_secondary=False)
        self.read_conn = SQLServerConnection(use_secondary=True)
        
        logger.info("数据采集器初始化完成")
    
    def get_collection_config(self) -> List[Dict[str, Any]]:
        """
        从副节点读取采集配置
        
        Returns:
            采集配置列表
        """
        logger.info("从副节点读取采集配置...")
        
        query = """
        SELECT 
            device_id,
            device_name,
            device_type,
            ip_address,
            port,
            collect_interval,
            data_points,
            is_enabled
        FROM dbo.CollectionConfig
        WHERE is_enabled = 1
        ORDER BY device_id
        """
        
        rows = self.read_conn.execute_query(query)
        
        configs = []
        for row in rows:
            config = {
                'device_id': row[0],
                'device_name': row[1],
                'device_type': row[2],
                'ip_address': row[3],
                'port': row[4],
                'collect_interval': row[5],
                'data_points': row[6],
                'is_enabled': row[7]
            }
            configs.append(config)
        
        logger.info(f"读取到 {len(configs)} 个采集配置")
        return configs
    
    def collect_device_data(self, device_config: Dict[str, Any]) -> List[Dict[str, Any]]:
        """
        采集单个设备数据（模拟）
        
        Args:
            device_config: 设备配置
        
        Returns:
            采集到的数据列表
        """
        logger.info(f"正在采集设备 {device_config['device_name']} 的数据...")
        
        # 这里模拟数据采集过程
        # 实际应用中，这里应该是真实的设备通信代码
        import random
        
        data_points = device_config['data_points'].split(',')
        collected_data = []
        
        for point in data_points:
            point = point.strip()
            data = {
                'device_id': device_config['device_id'],
                'data_point': point,
                'value': round(random.uniform(20, 100), 2),
                'timestamp': datetime.now(),
                'quality': 'GOOD'
            }
            collected_data.append(data)
        
        logger.info(f"设备 {device_config['device_name']} 采集到 {len(collected_data)} 个数据点")
        return collected_data
    
    def save_collected_data(self, data_list: List[Dict[str, Any]]):
        """
        保存采集数据到主节点
        
        Args:
            data_list: 采集数据列表
        """
        if not data_list:
            logger.warning("没有数据需要保存")
            return
        
        logger.info(f"正在保存 {len(data_list)} 条数据到主节点...")
        
        query = """
        INSERT INTO dbo.CollectionData 
            (device_id, data_point, value, timestamp, quality, create_time)
        VALUES 
            (?, ?, ?, ?, ?, GETDATE())
        """
        
        params_list = [
            (
                data['device_id'],
                data['data_point'],
                data['value'],
                data['timestamp'],
                data['quality']
            )
            for data in data_list
        ]
        
        affected_rows = self.write_conn.execute_many(query, params_list)
        logger.info(f"成功保存 {affected_rows} 条数据")
    
    def save_collection_log(self, device_id: int, status: str, message: str):
        """
        保存采集日志到主节点
        
        Args:
            device_id: 设备ID
            status: 状态（SUCCESS/FAILED）
            message: 消息
        """
        query = """
        INSERT INTO dbo.CollectionLog 
            (device_id, status, message, create_time)
        VALUES 
            (?, ?, ?, GETDATE())
        """
        
        self.write_conn.execute_non_query(query, (device_id, status, message))
        logger.debug(f"保存采集日志: 设备{device_id} - {status}")
    
    def query_history_data(self, device_id: int, start_time: datetime, end_time: datetime) -> pd.DataFrame:
        """
        从副节点查询历史数据
        
        Args:
            device_id: 设备ID
            start_time: 开始时间
            end_time: 结束时间
        
        Returns:
            历史数据DataFrame
        """
        logger.info(f"从副节点查询设备 {device_id} 的历史数据...")
        
        query = """
        SELECT 
            device_id,
            data_point,
            value,
            timestamp,
            quality
        FROM dbo.CollectionData
        WHERE device_id = ?
          AND timestamp BETWEEN ? AND ?
        ORDER BY timestamp DESC
        """
        
        df = self.read_conn.query_to_dataframe(query, (device_id, start_time, end_time))
        logger.info(f"查询到 {len(df)} 条历史数据")
        
        return df
    
    def run_collection_cycle(self):
        """运行一次完整的采集周期"""
        logger.info("=" * 60)
        logger.info("开始新的采集周期")
        logger.info("=" * 60)
        
        try:
            # 1. 从副节点读取采集配置
            configs = self.get_collection_config()
            
            if not configs:
                logger.warning("没有启用的采集配置")
                return
            
            # 2. 遍历每个设备进行采集
            for config in configs:
                try:
                    # 采集数据
                    collected_data = self.collect_device_data(config)
                    
                    # 保存到主节点
                    self.save_collected_data(collected_data)
                    
                    # 记录成功日志
                    self.save_collection_log(
                        config['device_id'],
                        'SUCCESS',
                        f"成功采集 {len(collected_data)} 个数据点"
                    )
                    
                except Exception as e:
                    logger.error(f"设备 {config['device_name']} 采集失败: {e}")
                    
                    # 记录失败日志
                    self.save_collection_log(
                        config['device_id'],
                        'FAILED',
                        str(e)
                    )
            
            logger.info("采集周期完成")
            
        except Exception as e:
            logger.error(f"采集周期执行失败: {e}")
            raise
    
    def close(self):
        """关闭所有连接"""
        logger.info("关闭数据库连接...")
        self.read_conn.close()
        self.write_conn.close()


def init_database_tables(conn: SQLServerConnection):
    """
    初始化数据库表结构
    
    Args:
        conn: 数据库连接（主节点）
    """
    logger.info("初始化数据库表结构...")
    
    # 创建采集配置表
    create_config_table = """
    IF NOT EXISTS (SELECT * FROM sys.tables WHERE name = 'CollectionConfig')
    BEGIN
        CREATE TABLE dbo.CollectionConfig (
            device_id INT PRIMARY KEY IDENTITY(1,1),
            device_name NVARCHAR(100) NOT NULL,
            device_type NVARCHAR(50) NOT NULL,
            ip_address NVARCHAR(50) NOT NULL,
            port INT NOT NULL,
            collect_interval INT NOT NULL DEFAULT 60,
            data_points NVARCHAR(500) NOT NULL,
            is_enabled BIT NOT NULL DEFAULT 1,
            create_time DATETIME NOT NULL DEFAULT GETDATE(),
            update_time DATETIME NOT NULL DEFAULT GETDATE()
        );
        
        -- 插入测试数据
        INSERT INTO dbo.CollectionConfig 
            (device_name, device_type, ip_address, port, collect_interval, data_points, is_enabled)
        VALUES
            ('温度传感器01', 'SENSOR', '192.168.1.101', 502, 60, 'temperature,humidity', 1),
            ('压力传感器01', 'SENSOR', '192.168.1.102', 502, 60, 'pressure,flow', 1),
            ('流量计01', 'METER', '192.168.1.103', 502, 60, 'flow_rate,total_flow', 1);
    END
    """
    conn.execute_non_query(create_config_table)
    
    # 创建采集数据表
    create_data_table = """
    IF NOT EXISTS (SELECT * FROM sys.tables WHERE name = 'CollectionData')
    BEGIN
        CREATE TABLE dbo.CollectionData (
            id BIGINT PRIMARY KEY IDENTITY(1,1),
            device_id INT NOT NULL,
            data_point NVARCHAR(100) NOT NULL,
            value FLOAT NOT NULL,
            timestamp DATETIME NOT NULL,
            quality NVARCHAR(20) NOT NULL,
            create_time DATETIME NOT NULL DEFAULT GETDATE(),
            INDEX IX_CollectionData_DeviceTime (device_id, timestamp),
            INDEX IX_CollectionData_Time (timestamp)
        );
    END
    """
    conn.execute_non_query(create_data_table)
    
    # 创建采集日志表
    create_log_table = """
    IF NOT EXISTS (SELECT * FROM sys.tables WHERE name = 'CollectionLog')
    BEGIN
        CREATE TABLE dbo.CollectionLog (
            id BIGINT PRIMARY KEY IDENTITY(1,1),
            device_id INT NOT NULL,
            status NVARCHAR(20) NOT NULL,
            message NVARCHAR(500),
            create_time DATETIME NOT NULL DEFAULT GETDATE(),
            INDEX IX_CollectionLog_Time (create_time)
        );
    END
    """
    conn.execute_non_query(create_log_table)
    
    logger.info("数据库表结构初始化完成")


def main():
    """主函数"""
    logger.info("=" * 60)
    logger.info("SQL Server 读写分离数据采集程序")
    logger.info("=" * 60)
    
    try:
        # 初始化数据库（仅首次运行需要）
        logger.info("检查数据库表结构...")
        with SQLServerConnection(use_secondary=False) as init_conn:
            init_database_tables(init_conn)
        
        # 创建数据采集器
        collector = DataCollector()
        
        # 持续采集（模拟）
        collect_count = 0
        max_cycles = 5  # 演示运行5个周期
        
        while collect_count < max_cycles:
            collect_count += 1
            
            logger.info(f"\n>>> 第 {collect_count}/{max_cycles} 次采集")
            
            # 运行采集周期
            collector.run_collection_cycle()
            
            # 演示：查询最近的历史数据
            if collect_count == 3:
                logger.info("\n>>> 演示：查询历史数据")
                from datetime import timedelta
                end_time = datetime.now()
                start_time = end_time - timedelta(hours=1)
                
                df = collector.query_history_data(1, start_time, end_time)
                if not df.empty:
                    logger.info(f"\n历史数据统计:\n{df.describe()}")
            
            # 等待下一次采集
            if collect_count < max_cycles:
                wait_seconds = 10
                logger.info(f"等待 {wait_seconds} 秒后进行下一次采集...")
                time.sleep(wait_seconds)
        
        # 关闭采集器
        collector.close()
        
        logger.info("\n程序执行完成")
        
    except KeyboardInterrupt:
        logger.info("\n用户中断程序")
    except Exception as e:
        logger.error(f"程序执行错误: {e}", exc_info=True)
        raise


if __name__ == "__main__":
    main()
