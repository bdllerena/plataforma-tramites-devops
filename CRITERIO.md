# Criterio

## 1. ADR-001: Estrategia de pipelines

**Contexto:** varios equipos (Go, Python, React) que deben desplegar sin depender de DevOps y una célula de 6 personas que mantiene el estándar.

**Decisión:** **workflows reutilizables centralizados + un pipeline delgado por repositorio, en GitHub Actions.** DevOps mantiene en un repo `platform-workflows` versionado (tags SemVer) los pasos build → scan → push → deploy de cada stack. Cada repo tiene un `deploy.yml` de unas 15 líneas que llama a `uses: org/platform-workflows/.github/workflows/cloudrun.yml@v1` con sus parámetros. La autenticación es WIF por repo y la SA es por servicio.

**Descartado:**
- *Pipeline 100 % centralizado (un orquestador que despliega todo):* se vuelve un cuello de botella y un punto único de falla, y quita autonomía y trazabilidad al equipo dueño del código.
- *Pipeline libre por repo (copiar y pegar):* cada repo deriva por su lado, los parches de seguridad hay que aplicarlos N veces y no hay estándar que auditar.
- *Cloud Build:* nativo e IAM-first, pero los checks de PR y la protección de ramas quedan fuera de donde trabaja el desarrollador. Además tiene un ecosistema de pasos más pobre y no se puede reutilizar entre organizaciones de GitHub. *GitLab CI:* el código ya vive en GitHub.

**Revisaría la decisión** si:
- la organización migra a GitLab,
- se exige que el build corra dentro del perímetro (VPC-SC, datos sensibles); ahí usaría Cloud Build con *private pools*,
- el costo en minutos de GitHub supera al de *runners* propios,
- o más del 20 % de los repos necesitan salirse del workflow estándar.

## 2. Cinco automatizaciones para el primer trimestre

**Criterio de orden:** primero lo que *desbloquea despliegues críticos y autonomía*, después lo que *reduce riesgo* y al final lo que *reduce toil*. Desempato con (impacto × frecuencia) ÷ esfuerzo, y cada una se apoya en la anterior.

1. **Golden path:** template de repo + workflows reutilizables (punto 1) para Go, Python y React. Es lo que pide el negocio: que los equipos desplieguen solos.
2. **Seguridad en el pipeline por defecto:** WIF en todos los repos (y borrar las llaves JSON existentes), gitleaks, escaneo de imágenes y SBOM. Si va en el golden path, cada repo lo hereda gratis.
3. **IaC con `plan` en PR, `apply` al fusionar y drift detection nocturna.** Elimina los cambios por consola, que son la principal fuente de incidentes no trazables.
4. **Despliegue progresivo con rollback automático:** canary en Cloud Run (`--no-traffic` + `update-traffic`) con smoke test y vuelta atrás si sube la tasa de errores. Baja el *change failure rate* sin frenar la frecuencia.
5. **Observabilidad como código:** SLO, uptime checks y alertas por servicio, generadas desde el template, más etiquetas y presupuestos de costo por equipo.

*Descarté para el Q1:* plataforma interna tipo Backstage (prematura con 6 personas) y migrar a GKE (Cloud Run cubre la carga).

## 3. Al menos 50 % de ingeniería, no solo operación

- **Hacerlo medible:** cada ticket o interrupción se etiqueta como `operación` o `ingeniería`. Sin datos no hay conversación.
- **Proteger el foco:** un *escudo* rotativo semanal (1–2 personas) absorbe interrupciones, soporte y on-call, y el resto trabaja en el roadmap. Lo repetitivo que atiende el escudo alimenta el backlog de automatización.
- **Error budget como árbitro:** si el SLO se cumple, se prioriza ingeniería. Si el budget se agota, se para lo nuevo y se trabaja en confiabilidad. Así se decide con datos y no por quién grita más fuerte.
- **Regla de escalamiento:** si la operación pasa del 50 % dos semanas seguidas, se automatiza o elimina la fuente principal de toil, y se renegocia con quien la origina (por ejemplo, devolviendo a los equipos dueños las tareas que pueden hacer en autoservicio).

**Qué revisaría cada semana (30 min):**
- % de tiempo en operación vs. ingeniería, por persona y para la célula.
- Las 3 principales fuentes de toil, con dueño de la automatización.
- Interrupciones y páginas fuera de horario.
- Consumo del error budget por servicio.
- Métricas DORA: frecuencia de despliegue, lead time, change failure rate, MTTR.
- Avance del roadmap de ingeniería.
- Solicitudes a DevOps que deberían ser autoservicio.
