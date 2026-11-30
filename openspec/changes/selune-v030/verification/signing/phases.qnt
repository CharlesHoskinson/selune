module phases {
  pure def allows(before: str, op: str, after: str, condition: str): bool = any {
    // pilot.reserve
    all { before == "ready", op == "reserve", after == "reserved", condition == "freshNonce" },
    // pilot.publish
    all { before == "reserved", op == "publish", after == "committed", condition == "durableReservation" },
    // pilot.bind
    all { before == "committed", op == "begin", after == "pending", condition == "boundPackage" },
    // pilot.finish
    all { before == "pending", op == "finish", after == "spent", condition == "boundRequest" },
    // pilot.recover
    all { before == "pending", op == "restore", after == "pending", condition == "storedRequest" },
  }
}

