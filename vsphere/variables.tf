############################################
# Variables de conexion a vSphere/vCenter
############################################
variable "vsphere_server" {
  description = "FQDN o IP del vCenter Server"
  type        = string
}

variable "vsphere_user" {
  description = "Usuario con permisos de lectura en vCenter"
  type        = string
}

variable "vsphere_password" {
  description = "Password del usuario de vCenter"
  type        = string
  sensitive   = true
}

variable "allow_unverified_ssl" {
  description = "Permite certificados SSL no confiables"
  type        = bool
  default     = true
}

############################################
# Variables para inventario (solo lectura)
############################################
variable "datacenter_name" {
  description = "Nombre del Datacenter en vSphere"
  type        = string
}

variable "vm_names" {
  description = "Nombres de VMs a consultar en vSphere"
  type        = set(string)
  default     = []
}

###############################################################
# Variables opcionales para gestion de power state (enc/apag)
# Se usan con terraform_data + govc (local-exec).
###############################################################
variable "target_vm_name" {
  description = "Nombre de la VM a administrar (power state)"
  type        = string
  default     = null
  nullable    = true
}

variable "target_power_action" {
  description = "Accion de energia a ejecutar: on u off"
  type        = string
  default     = null
  nullable    = true

  validation {
    condition = var.target_power_action == null || contains(["on", "off"], var.target_power_action)
    error_message = "target_power_action debe ser null, \"on\" u \"off\"."
  }
}

variable "vm_power_actions" {
  description = "Mapa de VM -> accion de energia (on/off) para ejecucion multiple"
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for v in values(var.vm_power_actions) : contains(["on", "off"], v)])
    error_message = "Todos los valores de vm_power_actions deben ser \"on\" u \"off\"."
  }
}

variable "power_execution_id" {
  description = "Identificador de ejecucion para forzar una nueva corrida de acciones de power (ej: fecha-hora)"
  type        = string
  default     = null
  nullable    = true
}
