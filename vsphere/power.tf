locals {
  effective_vm_power_actions = length(var.vm_power_actions) > 0 ? var.vm_power_actions : (
    var.target_vm_name != null && var.target_power_action != null ? { (var.target_vm_name) = var.target_power_action } : {}
  )
}

resource "terraform_data" "vm_power_action" {
  for_each = local.effective_vm_power_actions

  triggers_replace = {
    vm_name            = each.key
    action             = each.value
    power_execution_id = var.power_execution_id
  }

  input = {
    vm_name            = each.key
    action             = each.value
    power_execution_id = var.power_execution_id
  }

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-lc"]
    command = each.value == "on" ? "out=$(govc vm.power -on \"${each.key}\" 2>&1) || rc=$?; if [ \"$${rc:-0}\" -ne 0 ]; then if [[ \"$out\" == *\"current state (Powered on)\"* ]]; then echo \"VM ${each.key} ya encendida, no se ejecuta accion\"; exit 0; fi; echo \"$out\"; exit $${rc:-1}; fi; echo \"$out\"" : "out=$(govc vm.power -off \"${each.key}\" 2>&1) || rc=$?; if [ \"$${rc:-0}\" -ne 0 ]; then if [[ \"$out\" == *\"current state (Powered off)\"* ]]; then echo \"VM ${each.key} ya apagada, no se ejecuta accion\"; exit 0; fi; echo \"$out\"; exit $${rc:-1}; fi; echo \"$out\""
    environment = {
      GOVC_URL        = "https://${var.vsphere_server}"
      GOVC_USERNAME = var.vsphere_user
      GOVC_PASSWORD = var.vsphere_password
      GOVC_INSECURE = var.allow_unverified_ssl ? "1" : "0"
      GOVC_DATACENTER = var.datacenter_name
    }
  }
}
