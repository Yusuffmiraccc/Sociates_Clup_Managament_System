# Aşama 06 — Bütçe ve Finans ilişkileri

```mermaid
erDiagram
    Clubs ||--o{ ClubBudgets : receives
    ClubBudgets ||--o{ ExpenseRequests : funds
    Clubs ||--o{ ExpenseRequests : owns
    Events ||--o{ ExpenseRequests : justifies
    Users ||--o{ ExpenseRequests : requests
    Users ||--o{ ExpenseRequests : decides
    ExpenseRequests ||--o{ Payments : paid_by
    Users ||--o{ Payments : records
```

`ExpenseRequests` carries both `ClubID` and `EventID`; a composite FK enforces the event's club. A second composite FK enforces that its chosen `ClubBudgetID` belongs to that same club. `AcademicYear` is stored on `ClubBudgets`, so every request is assigned to a specific club/year budget.

Available budget is calculated as annual budget minus `Approved` expense request amounts. Payments are tracked separately and never reduce that function's balance.
