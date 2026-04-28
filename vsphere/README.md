# Terraform + vSphere en RHEL 9 (guia practica)

Este directorio tiene un ejemplo base para aprender Terraform conectado a vSphere.

## Que es Terraform y que podes hacer

Terraform es IaC (Infrastructure as Code): definis infraestructura en archivos `.tf` y la gestionas con comandos.

Con Terraform podes:
- Crear, modificar y eliminar infraestructura de forma declarativa.
- Consultar inventario existente (por ejemplo VMs en vSphere).
- Repetir entornos con consistencia (dev, qa, prod).
- Versionar infraestructura en Git.
- Integrar con CI/CD.

## Instalacion en RHEL 9 (pasos probados en este host)

Estos son los pasos que se ejecutaron y funcionaron:

```bash
sudo dnf install -y dnf-plugins-core
sudo dnf config-manager --add-repo https://rpm.releases.hashicorp.com/RHEL/hashicorp.repo
sudo dnf install -y terraform
terraform version
```

Resultado verificado:
- Terraform CLI instalado correctamente.
- Version CLI: `Terraform v1.14.9`

## Estructura del ejemplo

- `versions.tf`: version de Terraform y provider.
- `provider.tf`: configuracion de conexion a vCenter.
- `variables.tf`: variables de entrada (incluyendo credenciales sensibles).
- `main.tf`: data sources para datacenter y VMs.
- `outputs.tf`: salida con inventario de las VMs consultadas.
- `terraform.tfvars.example`: ejemplo de variables.
- `Conectando a vSphere.md`: guia detallada de conexion y explicacion de comandos.
- `Como prender y apagar mi equipo.md`: procedimiento para administrar encendido y apagado.
- `.gitignore`: evita subir secretos/estado local.

## Documentacion complementaria

Para el detalle completo de la conexion y que hace cada comando, revisar:
- [`Conectando a vSphere.md`](./Conectando%20a%20vSphere.md)
  - [`Como prender y apagar mi equipo.md`](./Como%20prender%20y%20apagar%20mi%20equipo.md)

`variables.tf` ahora esta separado por uso:
- conexion a vSphere/vCenter
- inventario (solo lectura)
- power state (opcional, para encendido/apagado)

Nota para encendido/apagado:
- este flujo requiere `govc` instalado en el host donde corre Terraform (ver [`Como prender y apagar mi equipo.md`](./Como%20prender%20y%20apagar%20mi%20equipo.md)).
- si necesitas re-ejecutar una accion sin cambios en config, usar `terraform apply -replace='terraform_data.vm_power_action["<vm>"]'`.
- alternativa a `-replace`: actualizar `power_execution_id` y ejecutar `terraform apply`.
- el cambio real de estado lo ejecuta `govc` contra vCenter, invocado por `local-exec` de Terraform.

## Buenas practicas incluidas

- Provider fijado con rango de version (`vmware/vsphere ~> 2.12`).
- Password marcada como `sensitive = true`.
- Uso de `terraform.tfvars.example` (sin subir credenciales reales).
- Uso de `set(string)` para lista sin duplicados de VMs.
- Archivos separados por responsabilidad.

## Como usar para conectar y listar VMs de vSphere

### 1) Preparar variables

```bash
cd /opt/terraform/vsphere
cp terraform.tfvars.example terraform.tfvars
```

Editar `terraform.tfvars` con tus datos reales:
- `vsphere_server`
- `vsphere_user`
- `vsphere_password`
- `datacenter_name`
- `vm_names` (VMs a consultar)

Ejemplo rapido de `vm_names`:

```hcl
vm_names = [
  "vm-app-01",
  "vm-db-01"
]
```

### 2) Inicializar y validar

```bash
terraform init
terraform fmt
terraform validate
```

Para que sirve cada comando:
- `terraform init`: descarga plugins/providers y deja listo el directorio de trabajo.
- `terraform fmt`: aplica formato estandar a los `.tf`.
- `terraform validate`: valida sintaxis y coherencia de la configuracion.

### 3) Consultar inventario (listado de VMs definidas)

```bash
terraform plan
```

Para que sirve:
- `terraform plan`: intenta conectarse a vSphere, lee los `data sources` y muestra que valores obtendria (sin crear ni cambiar recursos).

Para ver solo la salida estructurada:

```bash
terraform output vm_inventory
```

Formato JSON (util para scripts):

```bash
terraform output -json vm_inventory
```

Para que sirven:
- `terraform output vm_inventory`: muestra un resumen legible del inventario consultado.
- `terraform output -json vm_inventory`: entrega el mismo resultado en JSON para automatizar.

## Flujo corto: conectar a vSphere y listar VMs

1. Copiar variables de ejemplo:
   ```bash
   cp terraform.tfvars.example terraform.tfvars
   ```
2. Editar `terraform.tfvars` con `vsphere_server`, `vsphere_user`, `vsphere_password`, `datacenter_name` y `vm_names`.
3. Inicializar:
   ```bash
   terraform init
   ```
4. Probar conexion y lectura de inventario:
   ```bash
   terraform plan
   ```
5. Ver listado final de VMs:
   ```bash
   terraform output vm_inventory
   ```

Si `terraform plan` falla por certificado SSL, revisar `allow_unverified_ssl` o cargar un certificado valido en vCenter.

## Alternativa: variables por entorno (sin tfvars)

Tambien podes exportar variables con prefijo `TF_VAR_`:

```bash
export TF_VAR_vsphere_server="vcenter.midominio.local"
export TF_VAR_vsphere_user="administrator@vsphere.local"
export TF_VAR_vsphere_password="tu_password"
export TF_VAR_datacenter_name="DC01"
```

Y dejar `vm_names` en `terraform.tfvars` o pasarlo por `-var`.

## Importante sobre seguridad

- No subir `terraform.tfvars` a Git.
- Usar usuario de solo lectura para inventario.
- Si es posible, usar certificados validos (`allow_unverified_ssl = false`).

## Proximos pasos recomendados

- Agregar un modulo para clonar/provisionar VMs.
- Integrar `tflint` y `checkov` en CI.
- Separar estados por ambiente con backend remoto.
