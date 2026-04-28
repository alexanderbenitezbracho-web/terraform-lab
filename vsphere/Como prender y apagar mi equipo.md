# Como prender y apagar mi equipo

## Que mas valores se pueden traer de vSphere

Ademas de los campos ya usados (`id`, `default_ip_address`, `guest_ip_addresses`, `num_cpus`, `memory`), Terraform puede consultar muchos otros datos desde vSphere, por ejemplo:

- Datos de VM: `uuid`, `moid`, `firmware`, `hardware_version`, `change_version`.
- Sistema operativo invitado: `guest_id`, `guest_tools_status`, `guest_tools_version`.
- Almacenamiento y red: `disks`, `network_interface_types`, `scsi_type`.
- Ubicacion y jerarquia: `resource_pool_id`, `folder`, `host_system_id`.
- Objetos de inventario con otros data sources: `vsphere_network`, `vsphere_datastore`, `vsphere_cluster`, `vsphere_host`, `vsphere_resource_pool`.

Nota: los atributos disponibles dependen del tipo de bloque (`data` vs `resource`) y de la version del provider.

## Objetivo

Definir un protocolo operativo para encender y apagar una VM con Terraform sin recrearla, con pasos antes, durante y despues del cambio.

## Aclaracion importante

Para este caso de uso (encender/apagar una VM existente), Terraform por si solo con el provider `vmware/vsphere` no expone un atributo configurable `power_state` en `vsphere_virtual_machine`.

Por eso este laboratorio usa:
- Terraform para orquestar el flujo (`terraform_data` + `local-exec`).
- `govc` para ejecutar la accion de power contra vSphere.

## Prerrequisito adicional: instalar `govc` en RHEL 9

### Opcion recomendada (descarga binaria oficial)

```bash
cd /tmp
curl -L -o govc.tar.gz https://github.com/vmware/govmomi/releases/latest/download/govc_Linux_x86_64.tar.gz
tar -xzf govc.tar.gz
chmod +x govc
sudo mv govc /usr/local/bin/govc
govc version
```

Si `govc version` responde con version, el prerequisito queda cumplido.

### Opcion alternativa (paquete RPM)

```bash
cd /tmp
curl -L -o govmomi.rpm https://github.com/vmware/govmomi/releases/latest/download/govmomi_0.53.1_linux_amd64.rpm
sudo dnf install -y ./govmomi.rpm
govc version
```

## Protocolo que utiliza Terraform para encendido/apagado

Terraform no usa SSH a la VM para este caso.  
El flujo es:

1. Terraform carga el provider `vmware/vsphere`.
2. El provider se autentica en `vCenter` con `vsphere_user` y `vsphere_password`.
3. La comunicacion se realiza contra la API de vSphere sobre HTTPS (puerto 443), usando `govc` invocado por Terraform.
4. Terraform evalua los valores deseados (una VM con `target_*` o multiples VMs con `vm_power_actions`).
5. Si cambia `action` o `power_execution_id`, `terraform_data` se reemplaza (`triggers_replace`).
6. Durante ese reemplazo, Terraform ejecuta `govc vm.power -on` o `govc vm.power -off` para cada VM objetivo.
7. Si la VM ya esta en el estado solicitado, el flujo lo toma como exito (idempotente) y no falla el `apply`.

## Quien ejecuta cada parte (arquitectura de ejecucion)

Para entender exactamente que pasa, este es el rol de cada componente:

- Terraform CLI (tu terminal)
  - Lee `*.tf` y `terraform.tfvars`.
  - Calcula plan y aplica cambios.
  - Ejecuta el bloque `local-exec` cuando corresponde.
- Provider `vmware/vsphere`
  - Lo usa Terraform para los bloques `data.vsphere_*` (inventario/lectura).
  - No gestiona el encendido/apagado en este laboratorio.
- Recurso `terraform_data.vm_power_action`
  - Actua como disparador de acciones.
  - Con `triggers_replace`, fuerza recreacion cuando cambia `action` o `power_execution_id`.
- Provisioner `local-exec`
  - Se ejecuta en el host donde corre Terraform.
  - Llama a `govc vm.power ...`.
- `govc` (binario local)
  - Cliente CLI que habla con la API de vSphere/vCenter.
  - Ejecuta la accion real de encendido/apagado.
- vCenter / vSphere
  - Recibe la solicitud de `govc`.
  - Cambia el estado de la VM (poweredOn/poweredOff).

Resumen operativo:
- Quien decide: Terraform (segun `tfvars`).
- Quien ejecuta comando: `local-exec` + `govc`.
- Quien cambia la VM: vCenter.

Variables de entorno `govc` que usa `power.tf`:
- `GOVC_URL = https://<vsphere_server>`
- `GOVC_USERNAME = <vsphere_user>`
- `GOVC_PASSWORD = <vsphere_password>`
- `GOVC_INSECURE = 1|0` (segun `allow_unverified_ssl`)
- `GOVC_DATACENTER = <datacenter_name>`

Resumen:
- `target_power_action = "on"` -> solicita encendido.
- `target_power_action = "off"` -> solicita apagado.
- `vm_power_actions = { "vm1" = "on", "vm2" = "off" }` -> ejecuta acciones multiples en un solo plan/apply.
- `power_execution_id = "<id>"` -> fuerza nueva ejecucion sin usar `-replace` cuando cambias ese valor.

## Archivos que hay que tocar

### Archivos existentes

- `variables.tf`
  - ya contiene variables `target_*` para power state.
- `provider.tf`
  - mantiene conexion/autenticacion a vSphere.
- `terraform.tfvars` (o `*.auto.tfvars`)
  - define valores concretos del entorno.

### Archivo nuevo recomendado

- `power.tf`
  - define un `terraform_data` con `local-exec` para ejecutar `govc`.

Ejemplo base:

```hcl
resource "terraform_data" "vm_power_action" {
  for_each = local.effective_vm_power_actions

  provisioner "local-exec" {
    command = each.value == "on" ? "govc vm.power -on \"${each.key}\"" : "govc vm.power -off \"${each.key}\""
  }
}
```

## Que hacer antes del cambio (pre-check)

1. Confirmar que la VM objetivo es la correcta (nombre y entorno).
2. Confirmar permisos del usuario de vCenter para operaciones de power.
3. Tener una ventana operativa aprobada si la VM es productiva.
4. Confirmar el datacenter correcto en `datacenter_name` (si falta, `govc` devuelve "please specify a datacenter").
5. Inicializar y validar:
   ```bash
   terraform init
   terraform validate
   ```
6. Verificar que `govc` este instalado:
   ```bash
   govc version
   ```

## Procedimiento operativo (ejecucion)

### 1) Configurar estado deseado

En `terraform.tfvars`:

```hcl
target_vm_name      = "bastion-abenitez-nexusocp"
target_power_action = "off"
```

Para multiples VMs en un mismo plan (recomendado para iterar):

```hcl
vm_power_actions = {
  "bastion-abenitez-nexusocp" = "on"
  "vm-app-01"                 = "off"
  "vm-db-01"                  = "off"
}

# Cambiar este valor en cada ventana operativa para forzar ejecucion
# aun cuando vm_power_actions no haya cambiado.
power_execution_id = "2026-04-28-morning"
```

Donde se coloca:
- Archivo: `terraform.tfvars` (o `*.auto.tfvars`).
- Seccion: junto a variables operativas de power.

### 2) Revisar el plan

```bash
terraform plan
```

Que verificar en el plan:
- que apunte a `terraform_data.vm_power_action["<nombre-vm>"]`;
- que se va a ejecutar la accion esperada (`on` u `off`) sobre la VM correcta.

### Interpretacion de una salida real de `terraform plan`

Ejemplo:

```text
terraform_data.vm_power_action["bastion-abenitez-nexusocp"]: Refreshing state... [id=325ae28c-caaa-6514-f603-15d29bb8cba8]
data.vsphere_datacenter.dc: Reading...
data.vsphere_datacenter.dc: Read complete after 0s [id=datacenter-3]
data.vsphere_virtual_machine.vms["bastion-abenitez-nexusocp"]: Reading...
data.vsphere_virtual_machine.vms["bastion-abenitez-nexusocp"]: Read complete after 0s [id=423fcfcb-2994-2b5c-9bcb-77a2ccfe9239]

Terraform used the selected providers to generate the following execution plan. Resource actions are indicated with the following symbols:
-/+ destroy and then create replacement

Terraform will perform the following actions:

  # terraform_data.vm_power_action["bastion-abenitez-nexusocp"] is tainted, so must be replaced
-/+ resource "terraform_data" "vm_power_action" {
      ~ id     = "325ae28c-caaa-6514-f603-15d29bb8cba8" -> (known after apply)
      ~ output = {
          - action  = "on"
          - vm_name = "bastion-abenitez-nexusocp"
        } -> (known after apply)
        # (1 unchanged attribute hidden)
    }

Plan: 1 to add, 0 to change, 1 to destroy.
```

Que significa cada bloque:

- `Refreshing state...`
  - Terraform sincroniza el estado local con el estado actual.
- `data.vsphere_datacenter... Reading/Read complete`
  - Lee el datacenter en vSphere (solo consulta).
- `data.vsphere_virtual_machine... Reading/Read complete`
  - Lee datos de la VM objetivo (solo consulta).
- `-/+ destroy and then create replacement`
  - Se reemplazara un recurso (destruye y crea de nuevo ese recurso).
  - En este caso es `terraform_data`, no la VM de vSphere.
- `is tainted, so must be replaced`
  - El recurso fue marcado como defectuoso tras un fallo anterior y Terraform fuerza reemplazo.
- `~ id ... -> (known after apply)`
  - El ID cambiara cuando se vuelva a crear.
- `~ output ... -> (known after apply)`
  - Los valores de salida del recurso se recalculan al aplicar.
- `Plan: 1 to add, 0 to change, 1 to destroy`
  - Se crea 1 recurso y se destruye 1 recurso (el reemplazo de `terraform_data`).
- `Note: You didn't use the -out option...`
  - Recomienda guardar plan en archivo para garantizar que `apply` ejecute exactamente ese plan.

Importante:
- Esta salida NO indica borrado de la VM.
- Para confirmar, revisar que no aparezca `vsphere_virtual_machine` en acciones `destroy`.

### 3) Aplicar el cambio

```bash
terraform apply
```

Resultado esperado:
- Terraform actualiza el state.
- vSphere ejecuta encendido/apagado segun `target_power_action`.
- Si la VM ya estaba en ese estado, el flujo termina en OK sin error (comportamiento idempotente).

Si ejecutas varias VMs en paralelo (`vm_power_actions`):
- Puede completarse una VM y fallar otra en el mismo `apply`.
- En ese caso, corregir la VM fallida y volver a ejecutar `terraform apply`.

## Que hacer despues del cambio (post-check)

1. Verificar estado final en vCenter UI.
2. Ejecutar plan de confirmacion:
   ```bash
   terraform plan
   ```
   Debe quedar sin cambios pendientes para ese recurso.
3. Registrar evidencia operativa (hora, VM, operador, resultado).
4. Si aplica, volver a dejar `target_power_action = null` para evitar re-ejecuciones accidentales.

## Rollback rapido

- Si apagaste y necesitas volver a encender:
  - setear `target_power_action = "on"`
  - ejecutar `terraform plan && terraform apply`
- Si encendiste y necesitas apagar:
  - setear `target_power_action = "off"`
  - ejecutar `terraform plan && terraform apply`

## Referencias de esta guia

- Guia principal: [`README.md`](./README.md)
- Conexion e inventario: [`Conectando a vSphere.md`](./Conectando%20a%20vSphere.md)

## Buenas practicas

- Probar primero con una VM no critica.
- Separar estados: inventario y operaciones de power en workspaces/proyectos distintos si es posible.
- Usar backend remoto con locking y backup para trabajo en equipo.
- Evitar credenciales en texto plano; preferir variables de entorno o secret manager.

## Operacion sobre multiples VMs

Si queres apagar mas de un equipo, o aplicar distintos estados en un mismo plan (por ejemplo algunas VMs en `on` y otras en `off`), debes definir cada VM con su nombre de host y su estado deseado en el archivo de variables correspondiente (por ejemplo `terraform.tfvars` o `*.auto.tfvars`).

Ejemplo (agregar en `terraform.tfvars`):

```hcl
vm_power_actions = {
  "bastion-abenitez-nexusocp" = "on"
  "vm-app-01"                 = "off"
  "vm-db-01"                  = "off"
}
```

Donde se agrega:
- Archivo: `terraform.tfvars`
- Seccion: junto al resto de variables operativas (`target_*`, `vm_power_actions`).

Importante:
- Si definis `vm_power_actions`, Terraform itera automaticamente con `for_each` (una accion por VM).
- Si no definis `vm_power_actions`, se mantiene compatibilidad con modo simple (`target_vm_name` + `target_power_action`).
- No mezclar ambos modos en el mismo apply; usar preferentemente `vm_power_actions` para ejecuciones multi-VM.
- Si no queres usar `-replace`, cambia `power_execution_id` en cada corrida programada.

### Como ejecutar (paso a paso) para varias VMs

1. Editar `terraform.tfvars` y cargar `vm_power_actions`.
2. Ejecutar:
   ```bash
   terraform plan
   ```
3. Validar en el plan las entradas por VM:
   - `terraform_data.vm_power_action["bastion-abenitez-nexusocp"]`
   - `terraform_data.vm_power_action["vm-app-01"]`
   - `terraform_data.vm_power_action["vm-db-01"]`
4. Aplicar:
   ```bash
   terraform apply
   ```

### Automatizacion diaria sin `-replace`

Patron recomendado:
1. Definir `vm_power_actions` para la ventana (manana o noche).
2. Actualizar `power_execution_id` con un valor unico (timestamp o etiqueta de ventana) para forzar `replace` y re-ejecucion.
3. Ejecutar `terraform apply -auto-approve` desde cron.

Que sucede internamente en una corrida programada:
1. Cron/automation invoca `terraform apply`.
2. Terraform detecta cambio en `power_execution_id`.
3. `terraform_data.vm_power_action` se reemplaza.
4. En el create, corre `local-exec`.
5. `local-exec` llama `govc vm.power -on/-off`.
6. vCenter ejecuta la accion.
7. Terraform guarda resultado en `terraform.tfstate`.

Ejemplo en `terraform.tfvars` para encendido de manana:

```hcl
vm_power_actions = {
  "sentinel-1" = "on"
  "sentinel-2" = "on"
}
power_execution_id = "2026-04-29-morning"
```

Ejemplo para apagado nocturno (mismo archivo, nueva corrida):

```hcl
vm_power_actions = {
  "sentinel-1" = "off"
  "sentinel-2" = "off"
}
power_execution_id = "2026-04-29-night"
```

## Troubleshooting (casos reales)

### Caso 1: `terraform plan` muestra `No changes` y una VM sigue apagada

Que significa:
- Terraform no detecta cambios de configuracion, por lo tanto no re-ejecuta `local-exec`.
- En `terraform_data`, la accion de power ocurre al crear/reemplazar el recurso.

Como forzar una VM puntual:

```bash
terraform apply -replace='terraform_data.vm_power_action["sentinel-1"]'
```

Alternativa sin `-replace`:
- Cambiar `power_execution_id` en `terraform.tfvars`.
- Volver a ejecutar `terraform apply`.

Como forzar varias VMs:

```bash
terraform apply \
  -replace='terraform_data.vm_power_action["bastion-abenitez-nexusocp"]' \
  -replace='terraform_data.vm_power_action["sentinel-1"]'
```

### Caso 2: error `current state (Powered on|Powered off)`

Que significa:
- La VM ya estaba en el estado solicitado.

Comportamiento actual:
- `power.tf` trata ese caso como exito idempotente.
- No deberia cortar el `apply` por ese motivo.

### Caso 3: error `please specify a datacenter`

Que significa:
- Falta contexto de datacenter para resolver la VM por nombre.

Validar:
- `datacenter_name` correcto en `terraform.tfvars`.
- `GOVC_DATACENTER` se exporta desde Terraform (ya implementado en `power.tf`).

### Verificacion manual del estado real

```bash
GOVC_URL="https://<vcenter>" \
GOVC_USERNAME="<usuario>" \
GOVC_PASSWORD="<password>" \
GOVC_INSECURE=0 \
GOVC_DATACENTER="<datacenter>" \
govc vm.info "<nombre-vm>"
```

Buscar la linea:
- `Power state: poweredOn` o `Power state: poweredOff`.
