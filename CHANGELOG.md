## [v5.1.0]

### Added

| Issue | Comment |
|-------|---------|
| [#1777](https://github.com/wazuh/wazuh-indexer-plugins/issues/1777) | Add the `plugin:content_manager/sigma_filter/*` action groups for the Content Manager Sigma filters, and to `plugin:content_manager/promote/post` the detector refresh and the rule writes that re-send the rules a promoted Sigma filter targets |
| [#1780](https://github.com/wazuh/wazuh-indexer-plugins/issues/1780) | Add the `plugin:content_manager/effective_rule/get` action group for the Content Manager effective rule view, with the Security Analytics actions that compile and read the rule's query |
| [#1861](https://github.com/wazuh/wazuh-indexer-plugins/issues/1861) | Add the `plugin:wazuh/case/write` and `plugin:wazuh/case/documents/write` action groups to grant case management on findings and state documents |

### Changed

| Issue | Comment |
|-------|---------|

### Removed

| Issue | Comment |
|-------|---------|

### Fixed

| Issue | Comment |
|-------|---------|
| [#2237](https://github.com/wazuh/wazuh-indexer/issues/2237) | Fix package assembly on `main` by falling back to the `wazuh-installation-assistant` `main` branch for the version in development, whose release branch and tag do not exist yet |

## Prior versions
