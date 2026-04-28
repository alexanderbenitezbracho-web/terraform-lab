data "vsphere_datacenter" "dc" {
  name = var.datacenter_name
}

# Consulta detalles de cada VM indicada en var.vm_names.
data "vsphere_virtual_machine" "vms" {
  for_each      = var.vm_names
  name          = each.value
  datacenter_id = data.vsphere_datacenter.dc.id
}
