# Replication demo: MySQL 9.7 source -> replica, seeded via XtraBackup and a fake S3 bucket.
# Run the targets in order: source, load (second terminal), backup, s3, restore, attach, verify.
SHELL := /bin/bash
NET      := replication-proto_default
PXB      := percona/percona-xtrabackup:9.7
S3PATH   := fake-s3/my-demo-bucket/mysql/$(shell date +%F)
MYSQL_S  := docker compose exec -T -e MYSQL_PWD=rootpw source mysql -uroot
MYSQL_R  := docker compose exec -T -e MYSQL_PWD=rootpw replica mysql -uroot

.PHONY: run source load backup s3 restore attach verify status clean view_binlog


# Full demo end to end. Starts the write load in the background so the backup runs under load.
# Assumes a clean state; run `make clean` first if you ran the demo before.
run: source
	@$(MAKE) --no-print-directory load & load_pid=$$!; \
	sleep 3; \
	$(MAKE) --no-print-directory backup || { kill $$load_pid 2>/dev/null; exit 1; }; \
	wait $$load_pid
	@$(MAKE) --no-print-directory s3 restore attach
	@sleep 2
	@$(MAKE) --no-print-directory verify

source:
	docker compose up -d source
	@echo "Waiting for source..."; until $(MYSQL_S) -e "SELECT 1" >/dev/null 2>&1; do sleep 2; done
	$(MYSQL_S) -e "SELECT * FROM demo.orders; SELECT @@gtid_mode;"

load:
	for i in $$(seq 1 200); do $(MYSQL_S) -e "INSERT INTO demo.orders(item) VALUES ('during-backup-$$i')" 2>/dev/null; done

backup:
	docker run --rm --user root --network $(NET) \
	  -v $$PWD/source/data:/var/lib/mysql -v $$PWD/backups:/backup $(PXB) \
	  bash -c "xtrabackup --backup --host=source --user=backup --password='BkpPass#1' \
	    --datadir=/var/lib/mysql --target-dir=/backup/full1 && \
	    xtrabackup --prepare --target-dir=/backup/full1"
	cat backups/full1/xtrabackup_binlog_info

s3:
	mkdir -p $(S3PATH)
	tar -C backups -czf $(S3PATH)/full1.tar.gz full1
	shasum -a 256 $(S3PATH)/full1.tar.gz
	docker run --rm -v $$PWD/backups:/backup alpine rm -rf /backup/full1
	tar -C restore -xzf $(S3PATH)/full1.tar.gz

restore:
	docker run --rm --user root \
	  -v $$PWD/restore:/restore -v $$PWD/replica/data:/var/lib/mysql $(PXB) \
	  bash -c "xtrabackup --copy-back --target-dir=/restore/full1 --datadir=/var/lib/mysql && chown -R 999:999 /var/lib/mysql"
	docker compose --profile replica up -d replica
	@echo "Waiting for replica..."; until $(MYSQL_R) -e "SELECT 1" >/dev/null 2>&1; do sleep 2; done

attach:
	$(MYSQL_R) -e "STOP REPLICA; CHANGE REPLICATION SOURCE TO SOURCE_HOST='source', SOURCE_PORT=3306, \
	  SOURCE_USER='repl', SOURCE_PASSWORD='ReplPass#1', SOURCE_AUTO_POSITION=1, GET_SOURCE_PUBLIC_KEY=1; \
	  START REPLICA;"
	@$(MAKE) --no-print-directory status

status:
	$(MYSQL_R) -E -e "SHOW REPLICA STATUS" | grep -E "Running|Seconds_Behind|Last_.*Error"

verify:
	$(MYSQL_S) -e "INSERT INTO demo.orders(item) VALUES ('after-replication'); SELECT COUNT(*), @@gtid_executed FROM demo.orders;"
	@sleep 1
	$(MYSQL_R) -e "SELECT COUNT(*), @@gtid_executed FROM demo.orders;"

clean:
	docker compose --profile replica down
	docker run --rm -v $$PWD:/w alpine sh -c "rm -rf /w/source/data/* /w/replica/data/* /w/backups/* /w/restore/* /w/fake-s3/my-demo-bucket/*"


view_binlog:
	mysqlbinlog --base64-output=decode-rows -vv source/data/binlog.000002
