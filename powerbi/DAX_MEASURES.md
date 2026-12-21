# DAX measures

All measures are **already inside** the Power BI project. This page is for reading, for interview revision, or for rebuilding by hand.

## Core

**Delivered Orders**: Number of delivered orders

```dax
Delivered Orders =
COUNTROWS ( Delivery )
```

**Late Orders**: Orders that arrived after the promised day

```dax
Late Orders =
CALCULATE ( [Delivered Orders], KEEPFILTERS ( Delivery[Is Late] = 1 ) )
```

**Late %**: Share of orders that were late

```dax
Late % =
DIVIDE ( [Late Orders], [Delivered Orders] )
```

**On-Time %**: Share of orders delivered by the promised day

```dax
On-Time % =
DIVIDE ( [Delivered Orders] - [Late Orders], [Delivered Orders] )
```

**Avg Delivery Days**: Purchase to delivery

```dax
Avg Delivery Days =
AVERAGE ( Delivery[Total Days] )
```

**Avg Distance Km**: Straight-line seller to customer distance

```dax
Avg Distance Km =
AVERAGE ( Delivery[Distance Km] )
```

## Root cause

**Approval Days**: Purchase to payment approval

```dax
Approval Days =
AVERAGE ( Delivery[Approval Days Raw] )
```

**Seller Dispatch Days**: Approval to carrier handover

```dax
Seller Dispatch Days =
AVERAGE ( Delivery[Seller Days Raw] )
```

**Carrier Transit Days**: Carrier handover to customer

```dax
Carrier Transit Days =
AVERAGE ( Delivery[Transit Days Raw] )
```

**Share of Late Orders**: Each delay cause as a share of all late orders

```dax
Share of Late Orders =
DIVIDE ( [Late Orders], CALCULATE ( [Late Orders], ALLSELECTED ( Delivery[Delay Cause] ) ) )
```

**Seller-Caused Late Orders**: Late orders where the seller missed the dispatch deadline

```dax
Seller-Caused Late Orders =
CALCULATE ( [Late Orders], KEEPFILTERS ( Delivery[Delay Cause] IN { "Seller", "Both" } ) )
```

**Late % (busy routes)**: Late % only for routes with at least 1% of orders, so tiny routes do not mislead

```dax
Late % (busy routes) =
VAR RouteShare = DIVIDE ( [Delivered Orders], CALCULATE ( [Delivered Orders], ALLSELECTED ( Delivery[Route] ) ) )
RETURN IF ( RouteShare >= 0.01, [Late %] )
```

## Impact

**Avg Review**: Average review, 1 to 5

```dax
Avg Review =
AVERAGE ( Delivery[Review Score] )
```

**Bad Review %**: Share of reviews with 1 or 2 stars. ">= 1" keeps blank reviews out, because DAX treats blank as 0

```dax
Bad Review % =
DIVIDE (
    CALCULATE ( COUNTROWS ( Delivery ), KEEPFILTERS ( Delivery[Review Score] >= 1 && Delivery[Review Score] <= 2 ) ),
    COUNT ( Delivery[Review Score] )
)
```

**Avg Review (On Time)**: Average review of on-time orders

```dax
Avg Review (On Time) =
CALCULATE ( [Avg Review], Delivery[Is Late] = 0 )
```

**Avg Review (Late)**: Average review of late orders

```dax
Avg Review (Late) =
CALCULATE ( [Avg Review], Delivery[Is Late] = 1 )
```

**Bad Review % (On Time)**: Bad reviews among on-time orders

```dax
Bad Review % (On Time) =
CALCULATE ( [Bad Review %], Delivery[Is Late] = 0 )
```

**Bad Review % (Late)**: Bad reviews among late orders

```dax
Bad Review % (Late) =
CALCULATE ( [Bad Review %], Delivery[Is Late] = 1 )
```

**Late Order Value**: Product value of late orders. This is revenue at risk, not revenue lost

```dax
Late Order Value =
CALCULATE ( SUM ( Delivery[Product Value] ), KEEPFILTERS ( Delivery[Is Late] = 1 ) )
```

**Late Order Value (top 10 categories)**: Keeps only the 10 largest categories

```dax
Late Order Value (top 10 categories) =
IF (
    RANKX ( ALLSELECTED ( 'Product'[Category] ), [Late Order Value],, DESC ) <= 10,
    [Late Order Value]
)
```

## Action

**Late % (larger states)**: Late % only for states with at least 0.5% of orders

```dax
Late % (larger states) =
VAR StateShare = DIVIDE ( [Delivered Orders], CALCULATE ( [Delivered Orders], ALLSELECTED ( Customer[Customer State] ) ) )
RETURN IF ( StateShare >= 0.005, [Late %] )
```

**Excess Late Orders**: Late orders above what the overall rate would give. Shows only states 10 or more above

```dax
Excess Late Orders =
VAR OverallRate = CALCULATE ( [Late %], ALLSELECTED ( Customer[Customer State] ) )
VAR Excess = [Late Orders] - [Delivered Orders] * OverallRate
RETURN IF ( Excess >= 10, Excess )
```

**Late Orders (top 10 routes)**: Keeps only the 10 routes with the most late orders

```dax
Late Orders (top 10 routes) =
IF (
    RANKX ( ALLSELECTED ( Delivery[Route] ), [Late Orders],, DESC ) <= 10,
    [Late Orders]
)
```

**SP > RJ Share of Late Orders**: Weight of the Sao Paulo to Rio lane

```dax
SP > RJ Share of Late Orders =
DIVIDE (
    CALCULATE ( [Late Orders], Delivery[Route] = "SP > RJ" ),
    [Late Orders]
)
```

**Avoidable Late Orders (SP > RJ)**: Late orders avoided if Rio performed like Minas Gerais, a similar distance

```dax
Avoidable Late Orders (SP > RJ) =
VAR TargetRate = CALCULATE ( [Late %], Delivery[Route] = "SP > MG" )
VAR LaneOrders = CALCULATE ( [Delivered Orders], Delivery[Route] = "SP > RJ" )
VAR LaneLate = CALCULATE ( [Late Orders], Delivery[Route] = "SP > RJ" )
RETURN LaneLate - LaneOrders * TargetRate
```

**Top 50 Sellers Share of Seller-Caused**: How concentrated seller-caused delays are

```dax
Top 50 Sellers Share of Seller-Caused =
DIVIDE (
    SUMX (
        TOPN ( 50, ALLSELECTED ( Seller[Seller Code] ), [Seller-Caused Late Orders], DESC, Seller[Seller Code], ASC ),
        [Seller-Caused Late Orders]
    ),
    [Seller-Caused Late Orders]
)
```

## Titles

**Title Trend**: Chart title that updates with the slicers

```dax
Title Trend =
VAR Months = ADDCOLUMNS ( VALUES ( 'Date'[Month] ), "@Rate", [Late %] )
VAR Peak = TOPN ( 1, Months, [@Rate], DESC )
RETURN "Late deliveries peaked in " & FORMAT ( MAXX ( Peak, 'Date'[Month] ), "mmm yyyy" ) & " at " & FORMAT ( MAXX ( Peak, [@Rate] ), "0.0%" )
```

**Title States**: Chart title that updates with the slicers

```dax
Title States =
VAR States = ADDCOLUMNS ( VALUES ( Customer[Customer State] ), "@Rate", [Late % (larger states)] )
VAR Worst = TOPN ( 1, States, [@Rate], DESC )
RETURN MAXX ( Worst, Customer[Customer State] ) & " has the highest late rate: " & FORMAT ( MAXX ( Worst, [@Rate] ), "0.0%" )
```

**Title Stages**: Chart title that updates with the slicers

```dax
Title Stages =
VAR Extra =
    CALCULATE ( [Carrier Transit Days], Delivery[Is Late] = 1 )
        - CALCULATE ( [Carrier Transit Days], Delivery[Is Late] = 0 )
RETURN "Late orders spend " & FORMAT ( Extra, "0" ) & " extra days with the carrier"
```

**Title Cause**: Chart title that updates with the slicers

```dax
Title Cause =
"Carrier stage alone: " & FORMAT ( DIVIDE ( CALCULATE ( [Late Orders], Delivery[Delay Cause] = "Carrier" ), [Late Orders] ), "0%" ) & " of late orders"
```

**Title Review**: Chart title that updates with the slicers

```dax
Title Review =
"Reviews drop from " & FORMAT ( [Avg Review (On Time)], "0.0" ) & " on time to " & FORMAT ( [Avg Review (Late)], "0.0" ) & " when late"
```

**Title Excess**: Chart title that updates with the slicers

```dax
Title Excess =
VAR States = ADDCOLUMNS ( VALUES ( Customer[Customer State] ), "@Excess", [Excess Late Orders] )
VAR Worst = TOPN ( 1, States, [@Excess], DESC )
RETURN MAXX ( Worst, Customer[Customer State] ) & ": " & FORMAT ( MAXX ( Worst, [@Excess] ), "#,##0" ) & " more late than expected"
```

