///|
#xaml.type(namespace=@probes.TASKS)
pub(all) struct Board {
  #xaml.member(default=@probes.usual_limit)
  limit : Int64
  #xaml.member(default=@probes.High)
  priority : @probes.Priority
  #xaml.member(content=true)
  tasks : Array[@probes.WorkItem]
}
