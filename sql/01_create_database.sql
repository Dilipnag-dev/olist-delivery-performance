/* 01 - Create the database and its schemas. Run once in SSMS.
   stg = clean copy of the files | dw = star schema | rpt = views for Power BI | etl = load log */
IF DB_ID('OlistDelivery') IS NULL CREATE DATABASE OlistDelivery;
GO
USE OlistDelivery;
GO
IF SCHEMA_ID('stg') IS NULL EXEC('CREATE SCHEMA stg');
IF SCHEMA_ID('dw')  IS NULL EXEC('CREATE SCHEMA dw');
IF SCHEMA_ID('rpt') IS NULL EXEC('CREATE SCHEMA rpt');
IF SCHEMA_ID('etl') IS NULL EXEC('CREATE SCHEMA etl');
GO
