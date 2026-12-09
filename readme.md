# replication-proto

Hands-on MySQL 9.7 replication demo using Docker. A source is backed up with
Percona XtraBackup while under write load, the backup round-trips through a
fake S3 folder, is restored into a replica, and the replica attaches via GTID
auto-positioning.

Blog post: [MySQL Replication](https://kuhudocs.notion.site/Mysql-Replication-431721b00ac980cd8d41f52315e99f23)

Ports: source 3316, replica 3317 (to avoid a local MySQL on 3306).

## Steps (run from this folder)

| Command | What it does |
|---|---|
| `make run` | Run the whole demo end to end (starts from a clean state) |
| `make source` | Start the source (creates users and `demo.orders`) |
| `make load` | In a second terminal: 200 inserts while the backup runs |
| `make backup` | XtraBackup backup + prepare; prints binlog/GTID info |
| `make s3` | Tar to `fake-s3/`, delete the local backup, unpack into `restore/` |
| `make restore` | Copy back into `replica/data` and start the replica |
| `make attach` | `CHANGE REPLICATION SOURCE`, `START REPLICA`, show status |
| `make verify` | Insert on source; compare counts and GTID sets |
| `make clean` | Stop containers and wipe data directories |

Both `Replica_IO_Running` and `Replica_SQL_Running` should be `Yes`.
If XtraBackup rejects the server version, use a newer `percona-xtrabackup:9.7` tag.
If the replica shows permission errors, check the uid in `make restore` (999 = mysql in the image).
