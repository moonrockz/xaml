// The settings of a load, for the object writer and for the text reader that feeds it.

///|
/// The settings of a load, in the style of System.Xaml `XamlObjectWriterSettings`.
pub struct LoadSettings {
  /// The scope of the application that loads the document. The namespaces `clr-namespace:N` and
  /// `clr-namespace:N;assembly=` are in it, in names that converters and markup extensions resolve too.
  local_scope : String?
  /// How many object elements the text reader nests. The object writer has no limit of its own.
  max_depth : Int32
  /// How many markup extensions the text reader nests in one attribute value.
  max_extension_depth : Int32
  /// What every event adder of the load receives as its last argument.
  event_handlers : @nodes.XamlObject?
}

///|
/// The settings, with the defaults of `XamlTextReader::new`.
pub fn LoadSettings::new(
  local_scope? : String,
  max_depth~ : Int32 = 512,
  max_extension_depth~ : Int32 = 128,
  event_handlers? : @nodes.XamlObject,
) -> LoadSettings {
  { local_scope, max_depth, max_extension_depth, event_handlers, }
}
