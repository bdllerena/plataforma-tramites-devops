# Criterio

## 1. ADR-001: Estrategia de pipelines

**Contexto:** equipos en Go, Python y React que deben desplegar sin depender de DevOps; una célula de 6 personas mantiene el estándar.

**Decisión:** **workflows reutilizables centralizados + un pipeline delgado por repo, en GitHub Actions.** DevOps versiona (SemVer) en `platform-workflows` los pasos build → scan → push → deploy. Cada repo tiene un `deploy.yml` corto que llama a `cloudrun.yml@v1`. La autenticación es WIF por repo, con una SA por servicio.

**Descartado:**
- *Pipeline 100 % centralizado:* es un cuello de botella y un punto único de falla, y quita autonomía al equipo dueño.
- *Pipeline libre por repo:* cada uno deriva por su lado y los parches hay que aplicarlos N veces.
- *Cloud Build:* deja los checks de PR fuera de donde trabaja el desarrollador y tiene menos ecosistema. *GitLab CI:* el código vive en GitHub.

**Revisaría la decisión** si se migra a GitLab, si se exige build dentro del perímetro (VPC-SC: Cloud Build con *private pools*), si los minutos cuestan más que *runners* propios o si más del 20 % de los repos se sale del estándar.

## 2. Cinco automatizaciones para el primer trimestre

**Criterio:** primero lo que desbloquea despliegues y autonomía, luego lo que reduce riesgo y al final lo que reduce toil. Desempato con (impacto × frecuencia) ÷ esfuerzo; cada una se apoya en la anterior.

1. **Golden path:** template de repo + workflows reutilizables para Go, Python y React.
2. **Seguridad por defecto en el pipeline:** WIF en todos los repos (borrar llaves JSON), gitleaks, escaneo de imágenes y SBOM.
3. **IaC con `plan` en PR, `apply` al fusionar y drift detection** para eliminar cambios por consola.
4. **Canary con rollback automático** en Cloud Run: baja el *change failure rate* sin frenar despliegues.
5. **Observabilidad como código:** SLO, uptime checks y alertas por servicio desde el template.

*Descartado para el Q1:* Backstage (prematuro con 6 personas) y migrar a GKE.

## 3. Al menos 50 % de ingeniería

- **Medir:** cada ticket o interrupción se etiqueta `operación` o `ingeniería`.
- **Proteger el foco:** un *escudo* rotativo semanal (1–2 personas) absorbe interrupciones y on-call; lo repetitivo alimenta el backlog de automatización.
- **Error budget como árbitro:** si se cumple el SLO, ingeniería; si se agota, confiabilidad.
- **Escalar:** si la operación pasa del 50 % dos semanas seguidas, se automatiza la principal fuente de toil y se devuelve a los equipos lo que pueden hacer en autoservicio.

**Revisión semanal (30 min):** % operación vs. ingeniería, las 3 principales fuentes de toil con su dueño, páginas fuera de horario, consumo del error budget, DORA (frecuencia, lead time, change failure rate, MTTR) y solicitudes que deberían ser autoservicio.
