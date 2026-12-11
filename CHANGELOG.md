## [v5.0.0]

### Added

| Issue | Comment |
|-------|---------|
| [#1995](https://github.com/wazuh/wazuh-indexer/issues/1995) | Bundle the Wazuh Engine in the Wazuh Indexer packages and Docker images, and manage its lifecycle with the `wazuh-indexer` service |
| [#1105](https://github.com/wazuh/wazuh-indexer-plugins/issues/1105) | Bundle CTI content snapshots in the Wazuh Indexer packages |
| [#1927](https://github.com/wazuh/wazuh-indexer/issues/1927) [#1975](https://github.com/wazuh/wazuh-indexer/issues/1975) | Generate indexer credentials and TLS material at install time instead of shipping defaults |
| [#462](https://github.com/wazuh/wazuh-indexer-plugins/issues/462) [#1538](https://github.com/wazuh/wazuh-indexer/issues/1538) [#528](https://github.com/wazuh/wazuh-indexer-plugins/issues/528) [#1422](https://github.com/wazuh/wazuh-indexer-plugins/issues/1422) [#1195](https://github.com/wazuh/wazuh-indexer/issues/1195) | Add default Wazuh Indexer users and roles |
| [#1636](https://github.com/wazuh/wazuh-indexer/issues/1636) [#1662](https://github.com/wazuh/wazuh-indexer/issues/1662) [#2007](https://github.com/wazuh/wazuh-indexer/issues/2007) [#1249](https://github.com/wazuh/wazuh-indexer/issues/1249) [#1782](https://github.com/wazuh/wazuh-indexer/issues/1782) | Add performance improvements & default configurations |
| [#1299](https://github.com/wazuh/wazuh-indexer/issues/1299) [#1365](https://github.com/wazuh/wazuh-indexer/issues/1365) | Add support for ARM architecture in Wazuh Indexer Docker images |
| [#1576](https://github.com/wazuh/wazuh-indexer/issues/1576) | Add `workload-management` plugin |
| [#1271](https://github.com/wazuh/wazuh-indexer-plugins/issues/1271) | Add `opensearch-custom-codecs` plugin |
| [#857](https://github.com/wazuh/wazuh-indexer/issues/857) | Add `wazuh-indexer-setup` plugin |
| [#1996](https://github.com/wazuh/wazuh-indexer/issues/1996) | Add `wazuh-indexer-content-manager` plugin |
| [#1](https://github.com/wazuh/wazuh-indexer-reporting/issues/1) [#999](https://github.com/wazuh/wazuh-indexer/issues/999) | Add `wazuh-indexer-reports-scheduler` plugin, replacing `opensearch-reports-scheduler` |
| [#1](https://github.com/wazuh/wazuh-indexer-security-analytics/issues/1) [#1270](https://github.com/wazuh/wazuh-indexer/issues/1270) | Add `wazuh-indexer-security-analytics` plugin, a fork of `opensearch-security-analytics` |
| [#1](https://github.com/wazuh/wazuh-indexer-alerting/issues/1) | Add `wazuh-indexer-alerting` plugin, replacing `opensearch-alerting` |
| [#1](https://github.com/wazuh/wazuh-indexer-security/issues/1) [#2184](https://github.com/wazuh/wazuh-indexer/issues/2184) | Add `wazuh-indexer-security` plugin, a fork of `opensearch-security`, replacing the Maven Central release |
| [#2](https://github.com/wazuh/wazuh-indexer-notifications/issues/2) [#1335](https://github.com/wazuh/wazuh-indexer/issues/1335) | Add `wazuh-indexer-notifications` and `wazuh-indexer-notifications-core` plugins, replacing `opensearch-notifications` and `opensearch-notifications-core` |

### Changed

| Issue | Comment |
|-------|---------|
| [#2020](https://github.com/wazuh/wazuh-indexer/issues/2020) | Keep the indexer's credentials, CA and what it publishes for the other components under `/etc/wazuh-indexer` (`export/`, `ca/`, `local.env`) instead of the shared `/etc/wazuh`, make the configuration directory root-owned, run `securityadmin` as root, issue every certificate through `openssl ca` (ten years, backdated one day), and declare only `openssl`, `iproute` and the account tools as host dependencies |
| [#874](https://github.com/wazuh/wazuh-indexer/issues/874) [#1000](https://github.com/wazuh/wazuh-indexer/issues/1000) [#1086](https://github.com/wazuh/wazuh-indexer/issues/1086) [#1177](https://github.com/wazuh/wazuh-indexer/issues/1177) [#1207](https://github.com/wazuh/wazuh-indexer/issues/1207) [#1284](https://github.com/wazuh/wazuh-indexer/issues/1284) [#1332](https://github.com/wazuh/wazuh-indexer/issues/1332) [#1410](https://github.com/wazuh/wazuh-indexer/issues/1410) [#1341](https://github.com/wazuh/wazuh-indexer/issues/1341) | Upgrade to OpenSearch 3.6.0 and JDK 25 |
| [#1653](https://github.com/wazuh/wazuh-indexer/issues/1653) [#1661](https://github.com/wazuh/wazuh-indexer/issues/1661) | Refuse package upgrades from Wazuh Indexer 4.x, which require a clean installation |
| [#1927](https://github.com/wazuh/wazuh-indexer/issues/1927) | Ship the `admin`, `kibanaserver` and `wazuh-manager` users without a usable password hash |
| [#1670](https://github.com/wazuh/wazuh-indexer/issues/1670) | Enable memory locking (`bootstrap.memory_lock`) by default |
| [#1080](https://github.com/wazuh/wazuh-indexer/issues/1080) | Disable multi-tenancy by default |
| [#1572](https://github.com/wazuh/wazuh-indexer/issues/1572) | Set `OPENSEARCH_TMPDIR` to `/var/lib/wazuh-indexer/tmp` to avoid exhausting the `/tmp` partition |
| [#1581](https://github.com/wazuh/wazuh-indexer/issues/1581) | Log the disabled automatic import of dangling indices at `INFO` instead of `WARN` on every startup |
| [#1998](https://github.com/wazuh/wazuh-indexer/issues/1998) | Enable transport hostname verification (`transport.ssl.enforce_hostname_verification`) by default |
| [#2062](https://github.com/wazuh/wazuh-indexer/issues/2062) | Set `path.repo` to `/var/lib/wazuh-indexer/backup` and ship that directory, so a filesystem snapshot repository can be registered without editing `opensearch.yml` and restarting |
| [#2040](https://github.com/wazuh/wazuh-indexer/issues/2040) | Store the security plugin's audit events by default in the `security-auditlogs` data stream, deleted after 90 days |
| [#2148](https://github.com/wazuh/wazuh-indexer/issues/2148) | Set the alerting, `MergeSchedulerConfig` and `PluginsService` loggers to `WARN` by default to stop INFO lines repeated on every monitor run |


### Removed

| Issue | Comment |
|-------|---------|
| [#893](https://github.com/wazuh/wazuh-indexer/issues/893) [#874](https://github.com/wazuh/wazuh-indexer/issues/874) | Remove deprecated OpenSearch settings in 3.0.0 from `opensearch.yml` |
| [#891](https://github.com/wazuh/wazuh-indexer/issues/891) | Remove `opensearch-performance-analyzer` plugin |
| [#1272](https://github.com/wazuh/wazuh-indexer-plugins/issues/1272) | Remove `opensearch-anomaly-detection` plugin |
| [#1272](https://github.com/wazuh/wazuh-indexer-plugins/issues/1272) | Remove `opensearch-asynchronous-search` plugin |
| [#1577](https://github.com/wazuh/wazuh-indexer/issues/1577) | Remove `opensearch-knn` plugin |
| [#1582](https://github.com/wazuh/wazuh-indexer/issues/1582) | Remove `opensearch-ml` plugin |
| [#1577](https://github.com/wazuh/wazuh-indexer/issues/1577) | Remove `opensearch-neural-search` plugin |
| [#1272](https://github.com/wazuh/wazuh-indexer-plugins/issues/1272) | Remove `opensearch-observability` plugin |
| [#1580](https://github.com/wazuh/wazuh-indexer/issues/1580) | Remove `opensearch-sql` plugin |
| [#1927](https://github.com/wazuh/wazuh-indexer/issues/1927) | Remove the OpenSearch demo users `anomalyadmin`, `kibanaro`, `logstash`, `readall` and `snapshotrestore`, and the demo role mappings, including `own_index` for every user |

### Fixed

| Issue | Comment |
|-------|---------|
| [#1532](https://github.com/wazuh/wazuh-indexer/issues/1532) | Fix the ownership and permissions of `/etc/default/wazuh-indexer` in DEB packages |
| [#1951](https://github.com/wazuh/wazuh-indexer/issues/1951) | Fix the `wazuh-indexer` user and group left behind when the package is purged, and hand the files it keeps over to root |
| [#2210](https://github.com/wazuh/wazuh-indexer/pull/2210) | Fix the order of the RPM package changelog so the 5.0.0 entry comes before 4.14.12 |

## Prior versions
