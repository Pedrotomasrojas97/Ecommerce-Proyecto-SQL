USE AdventureWorks2025
GO

/* =====================================================================
   FASE 1 - EXPLORAR (conociendo los datos antes de analizar)
   ===================================================================== */


-- ACA VEMOS QUE TABLAS EXISTEN Y DE QUE ESQUEMA SON?--



SELECT TABLE_SCHEMA, TABLE_NAME
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_TYPE = 'BASE TABLE'
ORDER BY TABLE_SCHEMA, TABLE_NAME;

-- LAS 6 TABLAS QUE MAS USARÉ 

SELECT TOP 10 * FROM Sales.SalesOrderHeader;   -- el "ticket": 1 fila por pedido
SELECT TOP 10 * FROM Sales.SalesOrderDetail;   -- las lineas: 1 fila por producto del pedido
SELECT TOP 10 * FROM Sales.Customer;           -- clientes
SELECT TOP 10 * FROM Person.Person;            -- nombres de las personas
SELECT TOP 10 * FROM Production.Product;       -- productos
SELECT TOP 10 * FROM Sales.SalesTerritory;     -- territorios / regiones


-- Nota: PersonID es NULL cuando el cliente es una tienda (StoreID presente). 
-- Se utiliza LEFT JOIN para no perder ventas B2B en el análisis.


-- Cuantos pedidos son online y cuantos no (tienda fisica / revendedores)?


SELECT OnlineOrderFlag, COUNT(*) AS Pedidos
FROM Sales.SalesOrderHeader
GROUP BY OnlineOrderFlag;


--  Que rango de fechas cubren los pedidos online?


SELECT MIN(OrderDate) AS PrimerPedido, MAX(OrderDate) AS UltimoPedido
FROM Sales.SalesOrderHeader
WHERE OnlineOrderFlag = 1;



-- ESQUEMA PROPIO PARA NO MEZCLAR CON LAS ORGINALES --

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'ecom')
    EXEC('CREATE SCHEMA ecom');
GO

--  Vista principal: una fila por producto vendido en cada pedido online --

    CREATE OR ALTER VIEW ecom.vw_LineasVenta AS
    SELECT
    h.SalesOrderID,
    h.OrderDate,
    h.CustomerID,
    pe.FirstName + ' ' + pe.LastName AS Cliente,
    t.Name                           AS Territorio,
    t.[Group]                        AS Region,
    d.ProductID,
    p.Name                           AS Producto,
    ISNULL(pc.Name, 'Sin categoria')    AS Categoria,
    ISNULL(ps.Name, 'Sin subcategoria') AS Subcategoria,
    d.OrderQty,
    d.UnitPrice,
    d.UnitPriceDiscount,
    d.LineTotal,                              -- ingreso de la linea (sin impuestos ni envio)
    p.StandardCost                   AS CostoEstandar
    FROM Sales.SalesOrderHeader h
JOIN Sales.SalesOrderDetail d      ON d.SalesOrderID = h.SalesOrderID
JOIN Production.Product p          ON p.ProductID = d.ProductID
LEFT JOIN Production.ProductSubcategory ps ON ps.ProductSubcategoryID = p.ProductSubcategoryID
LEFT JOIN Production.ProductCategory pc    ON pc.ProductCategoryID = ps.ProductCategoryID
LEFT JOIN Sales.Customer c         ON c.CustomerID = h.CustomerID
LEFT JOIN Person.Person pe         ON pe.BusinessEntityID = c.PersonID
LEFT JOIN Sales.SalesTerritory t   ON t.TerritoryID = h.TerritoryID
     WHERE h.OnlineOrderFlag = 1;
    GO

SELECT TOP 20 * FROM ecom.vw_LineasVenta;
GO



/* =====================================================================
           PREGUNTAS BASICAS (KPIs de cualquier tienda online)
   ===================================================================== */

   -- Cuantos pedidos, clientes e ingresos tiene la tienda? Cual es el ticket promedio? --

    SELECT
    COUNT(DISTINCT SalesOrderID)                       AS Pedidos,
    COUNT(DISTINCT CustomerID)                         AS Clientes,
    SUM(LineTotal)                                     AS Ingresos,
    SUM(LineTotal) / COUNT(DISTINCT SalesOrderID)      AS TicketPromedio
    FROM ecom.vw_LineasVenta;

   -- Como evolucionan las ventas por año y mes? --

    SELECT
    YEAR(OrderDate)  AS Año,
    MONTH(OrderDate) AS Mes,
    COUNT(DISTINCT SalesOrderID) AS Pedidos,
    SUM(LineTotal)               AS Ingresos
    FROM ecom.vw_LineasVenta
    GROUP BY YEAR(OrderDate), MONTH(OrderDate)
    ORDER BY Año, Mes;

  -- Cuales son los 10 productos que mas ingresos generan? --
     
    SELECT TOP 10
    Producto,
    SUM(OrderQty) AS UnidadesVendidas,
    SUM(LineTotal) AS Ingresos
    FROM ecom.vw_LineasVenta
    GROUP BY Producto
    ORDER BY Ingresos DESC;


  -- Cuanto vende cada categoria y que porcentaje del total representa? -- 

    SELECT
    Categoria,
    SUM(LineTotal) AS Ingresos,
    CAST(100.0 * SUM(LineTotal) / SUM(SUM(LineTotal)) OVER () AS DECIMAL(5,2)) AS PorcentajeDelTotal
    FROM ecom.vw_LineasVenta
    GROUP BY Categoria
    ORDER BY Ingresos DESC;

 -- En que territorios / regiones se vende mas? -- 

    SELECT Region, Territorio, COUNT(DISTINCT SalesOrderID) AS Pedidos, SUM(LineTotal) AS Ingresos
    FROM ecom.vw_LineasVenta
    GROUP BY Region, Territorio
    ORDER BY Ingresos DESC;

 -- Quienes son los 10 mejores clientes?

    SELECT TOP 10
    CustomerID, Cliente,
    COUNT(DISTINCT SalesOrderID) AS Pedidos,
    SUM(LineTotal)               AS TotalComprado
    FROM ecom.vw_LineasVenta
    GROUP BY CustomerID, Cliente
    ORDER BY TotalComprado DESC;




    /* =====================================================================
             PREGUNTAS INTERMEDIAS (lo que piden los gerentes)
       ===================================================================== */



       -- Cuanto crecio (o cayo) cada mes respecto al anterior? -- 

     WITH mensual AS (
    SELECT DATEFROMPARTS(YEAR(OrderDate), MONTH(OrderDate), 1) AS Mes,
           SUM(LineTotal) AS Ingresos
    FROM ecom.vw_LineasVenta
    GROUP BY DATEFROMPARTS(YEAR(OrderDate), MONTH(OrderDate), 1)
    )
    SELECT
    Mes,
    Ingresos,
    LAG(Ingresos) OVER (ORDER BY Mes) AS IngresosMesAnterior,
    CAST(100.0 * (Ingresos - LAG(Ingresos) OVER (ORDER BY Mes))
         / NULLIF(LAG(Ingresos) OVER (ORDER BY Mes), 0) AS DECIMAL(10,2)) AS CrecimientoPct
    FROM mensual
    ORDER BY Mes;


    -- Cuantos clientes NUEVOS y cuantos RECURRENTES compran cada mes?--


    WITH pedidos AS (
    SELECT
        h.CustomerID,
        DATEFROMPARTS(YEAR(h.OrderDate), MONTH(h.OrderDate), 1) AS Mes,
        DATEFROMPARTS(YEAR(MIN(h.OrderDate) OVER (PARTITION BY h.CustomerID)),
                      MONTH(MIN(h.OrderDate) OVER (PARTITION BY h.CustomerID)), 1) AS MesPrimeraCompra
    FROM Sales.SalesOrderHeader h
    WHERE h.OnlineOrderFlag = 1
    )
    SELECT
    Mes,
    COUNT(DISTINCT CASE WHEN Mes = MesPrimeraCompra THEN CustomerID END) AS ClientesNuevos,
    COUNT(DISTINCT CASE WHEN Mes > MesPrimeraCompra THEN CustomerID END) AS ClientesRecurrentes
    FROM pedidos
    GROUP BY Mes
    ORDER BY Mes;

    -- Que productos terminados NUNCA se vendieron online? -- 

    SELECT p.ProductID, p.Name, p.ListPrice
    FROM Production.Product p
    WHERE p.FinishedGoodsFlag = 1
    AND NOT EXISTS (
    SELECT 1
    FROM Sales.SalesOrderDetail d
    JOIN Sales.SalesOrderHeader h ON h.SalesOrderID = d.SalesOrderID
    WHERE d.ProductID = p.ProductID
    AND h.OnlineOrderFlag = 1)
    ORDER BY p.Name;

   -- Cuales son los 3 productos mas vendidos DENTRO de cada categoria? -- 

    WITH ventas AS (
    SELECT Categoria, Producto, SUM(LineTotal) AS Ingresos
    FROM ecom.vw_LineasVenta
    GROUP BY Categoria, Producto
    ),
    ranking AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY Categoria ORDER BY Ingresos DESC) AS Puesto
    FROM ventas
    )
    SELECT Categoria, Puesto, Producto, Ingresos
    FROM ranking
    WHERE Puesto <= 3
    ORDER BY Categoria, Puesto;


    -- P11. Cual es el margen (ganancia estimada) por categoria?
    -- Margen = ingresos - (unidades * costo estandar). Es una aproximacion:
    -- el costo estandar es el actual del producto, no el historico. --

    SELECT
    Categoria,
    SUM(LineTotal)                          AS Ingresos,
    SUM(OrderQty * CostoEstandar)           AS Costo,
    SUM(LineTotal) - SUM(OrderQty * CostoEstandar) AS Margen,
    CAST(100.0 * (SUM(LineTotal) - SUM(OrderQty * CostoEstandar)) / SUM(LineTotal) AS DECIMAL(5,2)) AS MargenPct
    FROM ecom.vw_LineasVenta
    GROUP BY Categoria
    ORDER BY Margen DESC;

    -- Por que compran los clientes online? (motivos de compra)--

    SELECT r.Name AS Motivo, r.ReasonType AS Tipo, COUNT(DISTINCT h.SalesOrderID) AS Pedidos
    FROM Sales.SalesOrderHeader h
    JOIN Sales.SalesOrderHeaderSalesReason hr ON hr.SalesOrderID = h.SalesOrderID
    JOIN Sales.SalesReason r                  ON r.SalesReasonID = hr.SalesReasonID
    WHERE h.OnlineOrderFlag = 1
    GROUP BY r.Name, r.ReasonType
    ORDER BY Pedidos DESC;

    -- Que metodo de envio se usa mas y cuanto se cobra de flete? -- 


    SELECT sm.Name AS MetodoEnvio, COUNT(*) AS Pedidos, SUM(h.Freight) AS FleteTotal
    FROM Sales.SalesOrderHeader h
    JOIN Purchasing.ShipMethod sm ON sm.ShipMethodID = h.ShipMethodID
    WHERE h.OnlineOrderFlag = 1
    GROUP BY sm.Name
    ORDER BY Pedidos DESC;

    -- P14. Productos que se compran juntos (analisis de canasta)--

    SELECT TOP 10
    pa.Name AS ProductoA,
    pb.Name AS ProductoB,
    COUNT(*) AS VecesJuntos
    FROM Sales.SalesOrderDetail a
    JOIN Sales.SalesOrderDetail b  ON b.SalesOrderID = a.SalesOrderID AND a.ProductID < b.ProductID
    JOIN Sales.SalesOrderHeader h  ON h.SalesOrderID = a.SalesOrderID AND h.OnlineOrderFlag = 1
    JOIN Production.Product pa     ON pa.ProductID = a.ProductID
    JOIN Production.Product pb     ON pb.ProductID = b.ProductID
    GROUP BY pa.Name, pb.Name
    ORDER BY VecesJuntos DESC;

    -- P15. Productos con stock bajo (que hay que reponer) --


    SELECT p.ProductID, p.Name, p.ReorderPoint, SUM(i.Quantity) AS StockActual
    FROM Production.Product p
    JOIN Production.ProductInventory i ON i.ProductID = p.ProductID
    GROUP BY p.ProductID, p.Name, p.ReorderPoint
    HAVING SUM(i.Quantity) <= p.ReorderPoint
    ORDER BY StockActual;
    GO 

    /* =====================================================================
   FASE 5 - NIVEL 3: REPORTES EMPRESARIALES
   Aprendes: vistas de reporte, NTILE, procedimientos almacenados
   ===================================================================== */


   -- R1. REPORTE EJECUTIVO MENSUAL (vista lista para Excel / Power BI) -- 

   
     CREATE OR ALTER VIEW ecom.vw_ReporteMensual AS
     WITH mensual AS (
     SELECT DATEFROMPARTS(YEAR(OrderDate), MONTH(OrderDate), 1) AS Mes,
           COUNT(DISTINCT SalesOrderID) AS Pedidos,
           COUNT(DISTINCT CustomerID)   AS Clientes,
           SUM(LineTotal)               AS Ingresos
    FROM ecom.vw_LineasVenta
    GROUP BY DATEFROMPARTS(YEAR(OrderDate), MONTH(OrderDate), 1)
    )
    SELECT
    Mes, Pedidos, Clientes, Ingresos,
    CAST(Ingresos / Pedidos AS DECIMAL(12,2)) AS TicketPromedio,
    LAG(Ingresos) OVER (ORDER BY Mes)         AS IngresosMesAnterior,
    CAST(100.0 * (Ingresos - LAG(Ingresos) OVER (ORDER BY Mes))
         / NULLIF(LAG(Ingresos) OVER (ORDER BY Mes), 0) AS DECIMAL(10,2)) AS CrecimientoPct
    FROM mensual;
    GO

    SELECT * FROM ecom.vw_ReporteMensual ORDER BY Mes;
    GO

    -- SEGMENTACION DE CLIENTES (RFM simplificado)
    -- Recencia = hace cuantos dias compro por ultima vez
    -- Frecuencia = cuantos pedidos hizo
    -- Monetario = cuanto gasto
    -- Usamos la ultima fecha de la base como "hoy", porque los datos son historicos.

    DECLARE @Hoy DATE = (SELECT MAX(OrderDate) FROM Sales.SalesOrderHeader WHERE OnlineOrderFlag = 1);

    WITH rfm AS (
    SELECT CustomerID,
           DATEDIFF(DAY, MAX(OrderDate), @Hoy) AS Recencia,
           COUNT(*)                            AS Frecuencia,
           SUM(SubTotal)                       AS Monetario
    FROM Sales.SalesOrderHeader
    WHERE OnlineOrderFlag = 1
    GROUP BY CustomerID
    ),
    puntajes AS (
    SELECT *,
           NTILE(4) OVER (ORDER BY Recencia DESC) AS R,   -- 4 = compro hace poco
           NTILE(4) OVER (ORDER BY Frecuencia)    AS F,   -- 4 = compra mucho
           NTILE(4) OVER (ORDER BY Monetario)     AS M    -- 4 = gasta mucho
    FROM rfm
    )
    SELECT
    Segmento = CASE
        WHEN R = 4 AND M >= 3 THEN 'VIP / Campeones'
        WHEN R >= 3           THEN 'Activos'
        WHEN R = 1            THEN 'Inactivos (recuperar)'
        ELSE 'En riesgo'
    END,
    COUNT(*)        AS Clientes,
    SUM(Monetario)  AS GastoTotal
    FROM puntajes
    GROUP BY CASE
        WHEN R = 4 AND M >= 3 THEN 'VIP / Campeones'
        WHEN R >= 3           THEN 'Activos'
        WHEN R = 1            THEN 'Inactivos (recuperar)'
        ELSE 'En riesgo'
    END
    ORDER BY GastoTotal DESC;
    GO

-- R3. PROCEDIMIENTO ALMACENADO: ventas por categoria en un periodo elegido
-- (un "reporte con parametros", lo que se le entrega a un usuario de negocio)--


     CREATE OR ALTER PROCEDURE ecom.usp_VentasPorPeriodo
    @Desde DATE,
    @Hasta DATE
    AS
    BEGIN
    SET NOCOUNT ON;
    SELECT
        Categoria,
        COUNT(DISTINCT SalesOrderID) AS Pedidos,
        SUM(OrderQty)                AS Unidades,
        SUM(LineTotal)               AS Ingresos
    FROM ecom.vw_LineasVenta
    WHERE OrderDate >= @Desde AND OrderDate < DATEADD(DAY, 1, @Hasta)
    GROUP BY Categoria
    ORDER BY Ingresos DESC;
    END;
    GO


    -- Probalo con un periodo que exista en tus datos:

EXEC ecom.usp_VentasPorPeriodo @Desde = '2022-01-01', @Hasta = '2022-12-31';    

/* =====================================================================
   ---------------------------------------------------------------------
   1. Ingresos por anio y por categoria (una fila por anio, una columna por categoria).
   2. Los 5 territorios con mayor ticket promedio.
   3. Clientes que compraron una sola vez y nunca volvieron.
   4. El mes con mejores ventas de cada anio.
   5. Ingresos acumulados mes a mes (pista: SUM() OVER (ORDER BY Mes)).
   6. Productos cuyo precio de lista este por debajo de su costo.
   7. Dias promedio entre la fecha del pedido y el envio (OrderDate vs ShipDate).
   8. Un procedimiento que reciba un CustomerID y devuelva todo su historial.
   ===================================================================== */