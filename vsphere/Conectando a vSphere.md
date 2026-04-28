# Conectando a vSphere

Este documento explica, paso a paso, como se conecta Terraform a vSphere y que hace cada comando durante la consulta de maquinas virtuales.

## Objetivo

- Conectarse a `vCenter` usando el provider `vmware/vsphere`.
- Leer informacion de un `datacenter`.
- Listar inventario de VMs definidas en `vm_names`.
- Guardar los outputs en el `state` sin cambiar infraestructura.

## Prerrequisitos

- Terraform instalado (`terraform version`).
- Archivos `.tf` presentes en este directorio.
- Archivo `terraform.tfvars` con datos reales.

## Separacion de variables (actual)

El archivo `variables.tf` esta dividido en tres grupos para evitar mezclar objetivos:

- Conexion a vSphere/vCenter:
  - `vsphere_server`
  - `vsphere_user`
  - `vsphere_password`
  - `allow_unverified_ssl`
- Inventario (consulta):
  - `datacenter_name`
  - `vm_names`
- Power state (opcional, solo si administras VM como `resource`):
  - `target_vm_name`
  - `target_power_action` (`on` / `off`)

Importante:
- Si solo consultas inventario, no necesitas setear variables `target_*`.
- Las variables `target_*` se usan cuando quieras encender/apagar desde Terraform ejecutando `govc` via `terraform_data`.

Ejemplo de variables minimas:

```hcl
vsphere_server       = "vcenter.midominio.local"
vsphere_user         = "administrator@vsphere.local"
vsphere_password     = "CAMBIAR_PASSWORD"
allow_unverified_ssl = true
datacenter_name      = "DC01"
vm_names             = ["vm-app-01", "vm-db-01"]
```

## Flujo y explicacion de comandos

### 1) Inicializar el directorio de trabajo

```bash
terraform init
```

Que hizo este comando:
- Descargo e inicializo el provider `vmware/vsphere`.
- Preparo el directorio `.terraform/`.
- Creo/actualizo `.terraform.lock.hcl` con la version del provider.

### 2) Formatear archivos Terraform

```bash
terraform fmt
```

Que hizo este comando:
- Ordeno y normalizo formato de archivos `.tf`.
- No conecta a vSphere ni cambia estado.

### 3) Validar configuracion

```bash
terraform validate
```

Que hizo este comando:
- Verifico sintaxis y referencias internas.
- Confirmo que los bloques de provider, data y outputs son coherentes.
- No consulta vSphere todavia.

### 4) Probar conexion y consultar inventario

```bash
terraform plan
```

Que hizo este comando:
- Uso credenciales de `terraform.tfvars` (o `TF_VAR_*`).
- Se conecto a `vsphere_server`.
- Consulto el `datacenter` (`data.vsphere_datacenter.dc`).
- Consulto cada VM definida en `vm_names` (`data.vsphere_virtual_machine.vms`).
- Mostro cambios solo en `Outputs`.

Cuando el plan muestra este mensaje:

`You can apply this plan to save these new output values to the Terraform state, without changing any real infrastructure.`

significa que:
- Terraform obtuvo datos reales desde vSphere.
- No se van a crear/modificar/eliminar recursos.
- Solo se actualizaran salidas en el archivo de estado.

### 5) Guardar outputs en el state

```bash
terraform apply
```

Que hizo este comando:
- Confirmo y guardo en `terraform.tfstate` los outputs calculados.
- No ejecuto cambios sobre infraestructura real en este caso.

### 6) Ver resultados

```bash
terraform output vm_inventory
terraform output -json vm_inventory
```

Que hizo cada comando:
- `terraform output vm_inventory`: muestra resumen legible.
- `terraform output -json vm_inventory`: entrega JSON para automatizacion.

## Interpretacion rapida del resultado

Si ves algo como:
- `datacenter_id = "datacenter-3"`
- `vm_inventory.<vm>.id`
- `vm_inventory.<vm>.num_cpus`
- `vm_inventory.<vm>.memory_mb`
- `vm_inventory.<vm>.guest_ip`

entonces la conexion fue exitosa y la VM fue encontrada en el datacenter indicado.

## Donde se define `vm_inventory`

`vm_inventory` NO es un valor por defecto de Terraform.

Se define manualmente en este proyecto, en el archivo `outputs.tf`, dentro del bloque:

```hcl
output "vm_inventory" {
  value = {
    for name, vm in data.vsphere_virtual_machine.vms :
    name => {
      id         = vm.id
      default_ip = vm.default_ip_address
      # ...
    }
  }
}
```

Eso significa:
- Terraform solo calcula y muestra `vm_inventory` porque existe ese `output`.
- Si eliminas o renombras ese bloque en `outputs.tf`, el output deja de existir con ese nombre.
- Los datos de base vienen del data source `data.vsphere_virtual_machine.vms`, que se alimenta con `vm_names`.

## Como limpiar el inventario consultado

Hay tres formas comunes, segun necesidad:

### Opcion A: no consultar ninguna VM (recomendado para limpiar salida)

Dejar `vm_names` vacio en `terraform.tfvars`:

```hcl
vm_names = []
```

Luego ejecutar:

```bash
terraform plan
terraform apply
```

Resultado:
- `vm_inventory` queda vacio (`{}`) en el state.
- No se toca infraestructura real.

### Opcion B: quitar una VM puntual del inventario

Eliminar ese nombre de `vm_names`, por ejemplo:

```hcl
vm_names = ["vm-db-01"]
```

Luego:

```bash
terraform plan
terraform apply
```

Resultado:
- Terraform deja de consultar la VM removida.
- El output `vm_inventory` se actualiza solo con las VMs restantes.

### Opcion C: limpiar estado local completo de este laboratorio

Si quieres reiniciar todo el estado local del proyecto:

```bash
rm -f terraform.tfstate terraform.tfstate.backup
```

Luego rearmar con:

```bash
terraform plan
terraform apply
```

Nota:
- Esto borra el historial local del state (solo usar cuando sabes el impacto).
- En este laboratorio de solo `data sources`, no destruye VMs en vSphere.

## Errores comunes

- `Unsupported attribute`: el output referencia un campo no soportado por el data source.
- `ServerFaultCode: Cannot complete login`: usuario/password invalidos o dominio incorrecto.
- `No datacenter found`: nombre de datacenter no coincide exactamente.
- VM no encontrada: revisar nombre exacto en `vm_names`.
