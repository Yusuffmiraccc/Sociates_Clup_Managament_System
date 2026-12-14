"""Fail-closed guards for opt-in SQL Server integration tests."""


def _connection_fields(connection_string):
    fields = {}
    current = []
    in_braces = False
    index = 0
    while index < len(connection_string):
        char = connection_string[index]
        if char == "}" and in_braces and index + 1 < len(connection_string) and connection_string[index + 1] == "}":
            current.extend(("}", "}"))
            index += 2
            continue
        if char == "{":
            in_braces = True
        elif char == "}" and in_braces:
            in_braces = False
        if char == ";" and not in_braces:
            _store_field(fields, current)
            current = []
        else:
            current.append(char)
        index += 1
    _store_field(fields, current)
    return fields


def _store_field(fields, characters):
    item = "".join(characters).strip()
    if not item or "=" not in item:
        return
    name, value = item.split("=", 1)
    value = value.strip()
    if value.startswith("{") and value.endswith("}"):
        value = value[1:-1].replace("}}", "}")
    fields[name.strip().lower()] = value


def require_connection_target(connection_string, expected_database, *, expected_server=None, label="SQL test"):
    """Validate the DSN destination before opening a connection."""
    if not connection_string:
        raise RuntimeError(f"{label} refused: an explicit test connection is required.")
    fields = _connection_fields(connection_string)
    database = fields.get("database") or fields.get("initial catalog")
    server = fields.get("server") or fields.get("address") or fields.get("addr") or fields.get("network address")
    if database != expected_database:
        raise RuntimeError(f"{label} refused: connection string must target {expected_database}.")
    if expected_server is not None and (server or "").casefold() != expected_server.casefold():
        raise RuntimeError(f"{label} refused: connection string must use the isolated {expected_server} endpoint.")


def require_strict_tls(connection_string, *, label="SQL test"):
    """Refuse opt-in live SQL tests unless encryption and certificate checks stay enabled."""
    if not connection_string:
        raise RuntimeError(f"{label} refused: an explicit strict-TLS connection is required.")
    fields = _connection_fields(connection_string)
    encrypt = fields.get("encrypt", "").casefold()
    trust_server_certificate = fields.get("trustservercertificate", "").casefold()
    if encrypt not in {"yes", "true"} or trust_server_certificate not in {"no", "false"}:
        raise RuntimeError(
            f"{label} refused: require Encrypt=yes and TrustServerCertificate=no."
        )


def require_current_database(connection, expected_database, *, label="SQL test"):
    """Check the server-selected database before any fixture write."""
    cursor = connection.cursor()
    cursor.execute("SELECT DB_NAME()")
    row = cursor.fetchone()
    actual = row[0] if row else None
    if actual != expected_database:
        try:
            connection.rollback()
        finally:
            raise RuntimeError(f"{label} refused: active database must be {expected_database}.")
