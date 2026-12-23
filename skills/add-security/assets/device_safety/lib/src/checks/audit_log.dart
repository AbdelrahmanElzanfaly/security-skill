/// What the lines a security audit reads begin with: the name aegis's probe
/// looks for in the device's log.
///
/// Only an audit build writes them (`DeviceSafetySettings.isAudit`). An app
/// that silences its log in a release build lets these lines through, in
/// that build alone.
const auditLogTag = 'AegisProbe:';
