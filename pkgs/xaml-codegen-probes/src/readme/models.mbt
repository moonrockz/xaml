// models.mbt

///|
#xaml.type(namespace="urn:tasks")
pub(all) struct Task {
  #xaml.member(is_name=true)
  id : String
  title : String
  #xaml.member(default=false)
  done : Bool
  after : Task?
  #xaml.member(content=true)
  tasks : Array[Task]
}
