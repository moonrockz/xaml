///|
/// Why a function of this package failed. The text names the property as `Owner.Name`, the type and, when there is one,
/// the value. An error of a callback or a handler is not one of these: it reaches the caller as it is.
#derive(Debug)
pub suberror DependencyError {
  /// Values of two registries were used together, or a function did not get the registry of a type.
  RegistryMismatch(String)
  /// A type or a property cannot be registered, or metadata cannot be applied.
  InvalidRegistration(String)
  /// The object has had a host value already.
  HostAlreadySet(String)
}

///|
/// The description for people.
pub impl Show for DependencyError with fn output(self, logger) {
  match self {
    RegistryMismatch(text) | InvalidRegistration(text) | HostAlreadySet(text) =>
      logger.write_string(text)
  }
}
