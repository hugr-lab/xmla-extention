---
description: Query SQL Server Analysis Services from Linux: tabular models with SELECT, cubes with MDX.
license: Apache-2.0
docs: https://hugr-lab.github.io/xmla-extention/
---

## Analysis Services from Linux, with nothing in between

xmla speaks the native protocol of SQL Server Analysis Services. The server needs no IIS in front of it, and your machine
needs no Windows components.

### Read a tabular model

```sql
-- p.ProductKey is text, like every column
SELECT p.EnglishProductName, n.note
FROM aw."AWTabular".DimProduct p
JOIN local_notes n ON p.ProductKey = n.k;
```

### Query a cube with MDX

```sql
-- cubes: a secret, see Connect
SELECT * FROM xmla_execute('secret=cubes',
  'SELECT {[Measures].[Sales Amount]}
     ON COLUMNS,
   TOPCOUNT(
     [Product].[Product Key].[Product Key].MEMBERS,
     5, [Measures].[Sales Amount]) ON ROWS
   FROM [AWCube]', catalog := 'AWMultidim');
```

## What you get

- **Models as schemas.** Attach a server, and its tabular models are schemas with tables. `SHOW ALL TABLES` lists them, and
  you join them with your own data.
- **DAX and MDX too.** `xmla_execute` sends your own statement and returns rows.
- **What is on the server.** `xmla_discover` lists cubes, measures, dimensions and levels.
- **Read only.** There is no way to write through an attached server, and `xmla_execute` refuses statements that are not
  queries. Still, give the account only the right to read.

## Connect

```sql
CREATE SECRET ssas (TYPE xmla, HOST 'ssas-host', PORT 2383,
  MECHANISM 'ntlm', USER 'reader', PASSWORD '...');
ATTACH 'secret=ssas' AS aw (TYPE xmla);
SHOW ALL TABLES;
```

Cubes are on a multidimensional instance. The example with MDX uses a second secret, for that instance:

```sql
CREATE SECRET cubes (TYPE xmla, HOST 'ssas-host', PORT 2384,
  MECHANISM 'ntlm', USER 'reader', PASSWORD '...');
```

`ATTACH` itself does not contact the server: a wrong address shows with the first query. More in
[Getting started](https://hugr-lab.github.io/xmla-extention/getting-started).

## Good to know

- It is for Linux. On macOS it works only as a build of your own. On Windows, use the extension `msolap`.
- It uses the Kerberos library of your system, and for NTLM its NTLM plugin: `libgssapi-krb5-2` and `gss-ntlmssp` on
  Debian and Ubuntu, `krb5-libs` and `gssntlmssp` on Red Hat systems. NTLM needs Ubuntu 24.04, Debian 12 or later:
  the plugin of Ubuntu 22.04 is too old.
- Tested with SQL Server 2022 and NTLM. Kerberos is built in but has not been tested with a real server. Azure Analysis
  Services and Power BI have not been tested either.
- The server needs a fixed port. Named instances are not looked up.
- Every column arrives as text: cast it, as in `CAST(SalesAmount AS DOUBLE)`.
- Name the columns you need. In our test with 60,398 rows, three columns took 37 seconds and one column 2.
- A `WHERE` on an attached table is applied by DuckDB after the rows have arrived. For large tables, filter with DAX in
  `xmla_execute`.
- The tables of a cube are listed but cannot be read with `SELECT`; use MDX.
