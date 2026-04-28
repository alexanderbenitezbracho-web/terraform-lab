output "datacenter_id" {
  description = "ID del datacenter consultado"
  value       = data.vsphere_datacenter.dc.id
}

output "vm_inventory" {
  description = "Resumen de las VMs consultadas"
  value = {
    for name, vm in data.vsphere_virtual_machine.vms :
    name => {
      id             = vm.id
      guest_ip       = vm.guest_ip_addresses
      default_ip     = vm.default_ip_address
      num_cpus       = vm.num_cpus
      memory_mb      = vm.memory
      guest_fullname = vm.guest_id
    }
  }
}
