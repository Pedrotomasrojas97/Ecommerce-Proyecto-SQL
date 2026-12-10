# Análisis de E-commerce con SQL Server

Proyecto de análisis de datos hecho en **SQL Server** con la base de ejemplo **AdventureWorks 2025**. Simula el trabajo de un analista de datos en una tienda online: se prepara la información, se responden preguntas de negocio y se arman reportes como los que piden las empresas.

---

## ¿De qué trata?

AdventureWorks es una empresa ficticia que vende bicicletas y accesorios. Sus ventas se hacen por varios canales, pero este proyecto se enfoca solo en las **compras por internet**, que son los pedidos con `OnlineOrderFlag = 1`. Esa parte de la base es la "tienda online" que se analiza.

**Objetivo:** responder preguntas como estas:

- ¿Cuánto vende la tienda y cómo evolucionan las ventas mes a mes?
- ¿Qué productos y categorías generan más ingresos?
- ¿Quiénes son los mejores clientes y cuáles dejaron de comprar?
- ¿En qué regiones se vende más?
- ¿Qué productos se compran juntos y cuáles necesitan reposición?

---

## Herramientas y conceptos usados

| Herramienta / concepto | Para qué se usó |
|---|---|
| SQL Server + SSMS | Motor de base de datos y editor de consultas |
| `JOIN` | Unir pedidos, productos, clientes y territorios |
| Vistas (`CREATE VIEW`) | Guardar una consulta larga con nombre para reutilizarla |
| `GROUP BY`, `SUM`, `COUNT` | Calcular totales, promedios y conteos |
| CTE (`WITH`) | Dividir consultas complejas en pasos legibles |
| Funciones de ventana (`LAG`, `ROW_NUMBER`, `NTILE`) | Comparar meses, hacer rankings y segmentar clientes |
| Procedimiento almacenado | Crear un reporte que recibe parámetros (fechas) |

---

## Cómo se organizó el proyecto (paso a paso)

### Paso 0 · Instalar la base
Se restauró el backup `AdventureWorks2025.bak` (versión OLTP) en SQL Server.

### Paso 1 · Explorar los datos
Antes de analizar, se reconoció la base: qué tablas existen, cómo se relacionan y qué fechas cubren los pedidos online. Es el paso que evita errores más adelante.

### Paso 2 · Crear el modelo de e-commerce
Se creó el esquema `ecom` y la vista **`ecom.vw_LineasVenta`**, que junta en una sola tabla virtual: pedido, fecha, cliente, territorio, producto, categoría, cantidad e ingreso. A partir de ahí, las consultas se escriben cortas y claras, sin repetir los `JOIN`.

### Paso 3 · Nivel 1: KPIs básicos
Las métricas que toda tienda online mira todos los días:

1. Pedidos, clientes, ingresos y **ticket promedio**
2. Ventas por año y mes
3. Top 10 productos por ingresos
4. Ventas por categoría y porcentaje del total
5. Ventas por región y territorio
6. Top 10 clientes

### Paso 4 · Nivel 2: análisis intermedio
Las preguntas que suelen hacer los gerentes:

7. Crecimiento de cada mes respecto al anterior
8. Clientes **nuevos vs. recurrentes** por mes
9. Productos que nunca se vendieron online
10. Top 3 productos dentro de cada categoría
11. Margen estimado por categoría
12. Motivos de compra de los clientes
13. Métodos de envío más usados y costo de flete
14. Productos que se compran juntos (análisis de canasta)
15. Productos con stock bajo

### Paso 5 · Nivel 3: reportes empresariales
- **Reporte ejecutivo mensual** (`ecom.vw_ReporteMensual`): una vista lista para conectar a Excel o Power BI.
- **Segmentación de clientes RFM**: agrupa a los clientes según qué tan recientemente compraron (*Recency*), con qué frecuencia (*Frequency*) y cuánto gastaron (*Monetary*). Resultado: VIP, Activos, En riesgo e Inactivos.
- **Procedimiento `ecom.usp_VentasPorPeriodo`**: devuelve las ventas por categoría entre dos fechas elegidas.

---

## Estructura del repositorio

```
ecommerce-adventureworks/
├── README.md
├── sql/
│   └── proyecto_ecommerce.sql   -> todo el proyecto, dividido por pasos
└── imagenes/                    -> capturas de los resultados
```

---

## Cómo reproducirlo

1. Descargá el backup `AdventureWorks2025.bak` (versión **OLTP**) desde la [documentación oficial de Microsoft](https://learn.microsoft.com/sql/samples/adventureworks-install-configure) y restauralo en SQL Server. El `.bak` no está incluido en este repositorio por su tamaño.
2. Abrí `sql/proyecto_ecommerce.sql` en SSMS.
3. Ejecutá el script **en orden, de a un bloque por vez** (seleccionar el bloque y presionar `F5`).

**Requisitos:** SQL Server 2019 o superior y SQL Server Management Studio (SSMS).

---

## Resultados

**Reporte mensual**

[![Reporte mensual](Imagenes/reporte_mensual.png)](Imagenes/reporte_mensual.png)

**Segmentación de clientes (RFM)**

[![Segmentación RFM](Imagenes/segmentacion_rfm.png)](Imagenes/segmentacion_rfm.png)

## Hallazgos principales

- **Dependencia de bicicletas:** Bikes genera el 96,46 % de los ingresos. Accesorios y ropa casi no aportan, por lo que conviene impulsarlos como venta cruzada.
- **Pocos productos concentran las ventas:** los 10 productos más vendidos son el 42 % de los ingresos.
- **Poca recompra:** el crecimiento viene de clientes nuevos y los recurrentes casi no aparecen.
- **Oportunidad de retención:** la mitad de los clientes está En riesgo o Inactiva y representa más del 50 % del gasto. Una campaña de recuperación tendría mucho impacto.


## Notas y limitaciones

- **Fechas:** en esta versión de la base, los pedidos comienzan en 2022. El rango exacto se obtiene con la consulta que calcula la primera y la última fecha de los pedidos online (`MIN(OrderDate)` y `MAX(OrderDate)`), en la fase de exploración del script. Rango real: _completar_.
- **Ingresos:** `LineTotal` es el ingreso de los productos, sin impuestos ni flete.
- **Margen:** es una estimación. Usa el costo estándar actual del producto, no el costo histórico.
- **RFM:** es una versión simplificada. Como muchos clientes compraron una sola vez, hay empates en la frecuencia.
- **Errores rojos en el editor:** si SSMS o Visual Studio marca errores en el esquema `ecom` antes de ejecutar, son del IntelliSense, porque esos objetos todavía no existen. Desaparecen al ejecutar el script y refrescar la caché con `Ctrl + Shift + R`.

---

## Posibles mejoras

- Dashboard en Power BI conectado a las vistas del esquema `ecom`.
- Análisis de cohortes de retención de clientes.
- Margen histórico exacto usando `ProductCostHistory`.

---

## Autor

**Pedro Rojas** · [LinkedIn](https://www.linkedin.com/in/pedrorojas97/) · [GitHub](https://github.com/Pedrotomasrojas97/)
