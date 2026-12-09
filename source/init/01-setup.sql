CREATE USER 'repl'@'%' IDENTIFIED BY 'ReplPass#1';
GRANT REPLICATION SLAVE ON *.* TO 'repl'@'%';
CREATE USER 'backup'@'%' IDENTIFIED BY 'BkpPass#1';
GRANT BACKUP_ADMIN, PROCESS, RELOAD, LOCK TABLES, REPLICATION CLIENT ON *.* TO 'backup'@'%';
GRANT SELECT ON performance_schema.* TO 'backup'@'%';
CREATE DATABASE demo;
CREATE TABLE demo.orders (id INT AUTO_INCREMENT PRIMARY KEY, item VARCHAR(50), ts TIMESTAMP DEFAULT NOW());
INSERT INTO demo.orders(item) VALUES ('before-backup-1'),('before-backup-2');
