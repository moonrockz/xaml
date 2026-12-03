// The positional parameters of markup extensions, which not all arguments can be (design D23).

///|
/// The attempt to describe the arguments of a markup extension as positional parameters.
priv struct PositionalAttempt {
  subject : Subject
  construction : Construction
  /// Whether the default constructor comes next, before `x:Arguments`.
  has_default : Bool
  children : Array[DescribedChild]
  /// Whether the objects in `children` can be in `x:Arguments` as they are: each one is for an argument itself, and no
  /// argument before it is an object that has to come first.
  mut is_reusable : Bool
  start : WalkMark
}

///|
/// How much is described.
priv struct WalkMark {
  objects : Int32
  later : Int32
  references : Int32
  places : Int32
}

///|
/// The markup extensions whose arguments are tried as positional parameters.
priv struct PositionalAttempts {
  /// How many of them are not described completely.
  mut open : Int32
  /// The numbers of the arguments that need an element. An argument is described again after a failed attempt, which
  /// would double the work at each level without them.
  elements : Map[Int32, Unit]
}

///|
/// Describe a markup extension with positional parameters, or without them when one of its arguments cannot be one.
fn GraphWalk::start_positional(
  self : GraphWalk,
  subject : Subject,
  construction : Construction,
  has_default : Bool,
) -> Unit raise SaveFailure {
  let { attempts, names, .. } = self
  attempts.open += 1
  self.steps.push(() => {
    attempts.open -= 1
    if attempts.open == 0 {
      attempts.elements.clear()
    }
  })
  self.describe_positional({
    subject,
    construction,
    has_default,
    children: [],
    is_reusable: true,
    start: {
      objects: self.objects.length(),
      later: self.later.length(),
      references: names.references.length(),
      places: names.places.length(),
    },
  })
}

///|
/// Describe the arguments that are left as positional parameters: text, or markup extensions that can be written in
/// braces (System.Xaml `TryAddPositionalParameters`).
fn GraphWalk::describe_positional(
  self : GraphWalk,
  attempt : PositionalAttempt,
) -> Unit raise SaveFailure {
  let { subject, construction, children, .. } = attempt
  let { arguments, parameters, .. } = construction
  if arguments.is_empty() {
    self.give_up(attempt)
    return
  }
  while children.length() < arguments.length() {
    let argument = arguments[children.length()]
    let conversion = self.parameter_conversion(
      subject.type_,
      parameters[children.length()],
    )
    let form = self.form_of(argument, conversion, conversion.reads_text)
    match form {
      Extension(converter) => {
        attempt.is_reusable = false
        let extension = self.extension_for(argument, conversion, converter)
        self.describe_parameter(attempt, argument, extension)
        return
      }
      Converted(_) | Element if self.is_extension(argument) => {
        self.describe_parameter(attempt, argument, argument)
        return
      }
      // The converters of strings and of nullable values give the empty text for null.
      Element if argument is Null &&
        conversion.reads_text &&
        conversion.converter is Some(converter) &&
        converter.can_convert_to(context=self.services, Text) =>
        children.push(Text(""))
      Element => {
        self.give_up(attempt)
        return
      }
      _ => {
        if argument is Object(_) {
          attempt.is_reusable = false
        }
        children.push(Text(self.text_of(argument, conversion, form)))
      }
    }
  }
  self.objects[subject.index].members.push(
    DescribedMember::directive(
      @syntax.positional_parameters_directive, children,
    ),
  )
  self.describe_state(subject, Some(construction))
}

///|
/// Describe `extension` as the positional parameter for `argument`, and then those after it when it can be one.
fn GraphWalk::describe_parameter(
  self : GraphWalk,
  attempt : PositionalAttempt,
  argument : @nodes.XamlValue,
  extension : @nodes.XamlValue,
) -> Unit raise SaveFailure {
  let { elements, .. } = self.attempts
  let number = if argument is Object(handle) &&
    self.names.find(handle) is None &&
    self.names.identities.object_of(handle) is Some({ number, .. }) {
    Some(number)
  } else {
    None
  }
  if number is Some(number) && elements.contains(number) {
    self.give_up(attempt)
    return
  }
  self.steps.push(() => {
    if attempt.children.last() is Some(child) &&
      child.is_attributable(self.objects) {
      self.describe_positional(attempt)
    } else {
      if number is Some(number) {
        elements[number] = ()
      }
      self.give_up(attempt)
    }
  })
  attempt.children.push(Object(self.object_of(extension)))
}

///|
/// Describe the object without positional parameters. What only the attempt came to is not in the document, where
/// System.Xaml would still refer to it.
fn GraphWalk::give_up(
  self : GraphWalk,
  attempt : PositionalAttempt,
) -> Unit raise SaveFailure {
  let { subject, construction, children, .. } = attempt
  if attempt.has_default {
    self.forget_since(attempt.start)
    self.describe_state(subject, None)
  } else if attempt.is_reusable {
    self.describe_arguments(subject, construction, children)
  } else {
    self.forget_since(attempt.start)
    self.describe_arguments(subject, construction, [])
  }
}

///|
/// Forget what was described since `mark`, but not the names that earlier objects got.
fn GraphWalk::forget_since(self : GraphWalk, mark : WalkMark) -> Unit {
  let { objects, names, later, .. } = self
  objects.truncate(mark.objects)
  later.truncate(mark.later)
  names.references.truncate(mark.references)
  for place in names.places[mark.places:] {
    names.definitions.remove(place)
  }
  names.places.truncate(mark.places)
  for _, request in names.requests {
    if request.owner is Some(owner) && owner >= mark.objects {
      request.owner = None
    }
  }
}

///|
/// The conversion of the arguments for `parameter` of a constructor of `type_`.
fn GraphWalk::parameter_conversion(
  self : GraphWalk,
  type_ : @schema.XamlType,
  parameter : @schema.XamlParameter,
) -> Conversion {
  let what = "the argument \{parameter.name} of \{type_.name}"
  match self.types.get_type(parameter.type_name) {
    Some(type_) => { ..self.conversion_of(type_), what, }
    None => { what, serializer: None, converter: None, reads_text: false, }
  }
}

///|
fn GraphWalk::is_extension(
  self : GraphWalk,
  value : @nodes.XamlValue,
) -> Bool raise SaveFailure {
  value is Object(_) && self.type_of(value).is_markup_extension()
}
