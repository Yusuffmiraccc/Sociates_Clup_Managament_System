# Societas — Güncel Mantıksal ERD

Bu ERD kaynak SQL şemalarındaki ana iş tablolarını özetler. Kesin sütun tipleri ve güncel canlı kurulum uyumu için `database/schema/` dosyalarına bakın. `AuditLogs` gibi bazı tablolarda bilerek genel FK kullanılmaması, denetim verisinin silinmesini önleme tasarımının parçasıdır. SQL Server 2025 canlı kataloğunda 29 kullanıcı tablosu görülmüştür; bu kavramsal şekil tüm kolonları ve sistem nesnelerini listelemez.

```mermaid
erDiagram
    Users ||--o{ UserRoles : has
    Roles ||--o{ UserRoles : assigned
    Users ||--o{ ClubMemberships : joins
    Clubs ||--o{ ClubMemberships : includes
    Clubs ||--o{ Events : organizes
    EventTypes ||--o{ Events : classifies
    Events ||--o{ EventParticipants : accepts
    Users ||--o{ EventParticipants : registers
    Events ||--o{ HallAllocations : uses
    Halls ||--o{ HallAllocations : allocated
    Events ||--o{ EquipmentAllocations : needs
    Equipment ||--o{ EquipmentAllocations : allocated
    Clubs ||--o{ ClubBudgets : receives
    Events ||--o{ ExpenseRequests : incurs
    ExpenseRequests ||--o{ Payments : settled_by
    Collaborations ||--o{ CollaborationClubs : connects
    Clubs ||--o{ CollaborationClubs : participates
    Collaborations ||--o{ CollaborationTasks : tracks
    Users ||--o{ CollaborationTasks : assigned
    Clubs ||--o{ ClubDocuments : stores
    Clubs ||--o{ ClubDecisions : records
    Clubs ||--o{ ClubTasks : owns
    Users ||--o{ ClubTasks : assigned
    Clubs ||--o{ ManagementHandovers : hands_over
    Users ||--o{ ManagementHandovers : outgoing
    Users ||--o{ ManagementHandovers : incoming
    ManagementHandovers ||--o{ HandoverDocuments : includes
    ClubDocuments ||--o{ HandoverDocuments : linked
    ManagementHandovers ||--o{ HandoverDecisions : includes
    ClubDecisions ||--o{ HandoverDecisions : linked
    ManagementHandovers ||--o{ HandoverTasks : includes
    ClubTasks ||--o{ HandoverTasks : linked
    AuditSigningKeys ||--o{ AuditLogs : signs
```

## Tablo kümeleri

- Kimlik ve rol: `Users`, `Roles`, `UserRoles`.
- Kulüp ve etkinlik: `Clubs`, `ClubMemberships`, `EventTypes`, `Events`, `EventParticipants`.
- Kaynak: `Halls`, `Equipment`, `HallAllocations`, `EquipmentAllocations`.
- Finans: `ClubBudgets`, `ExpenseRequests`, `Payments`.
- İş birliği: `Collaborations`, `CollaborationClubs`, `CollaborationTasks`.
- Kurumsal hafıza ve devir: `ClubDocuments`, `ClubDecisions`, `ClubTasks`, `ManagementHandovers`, `HandoverDocuments`, `HandoverDecisions`, `HandoverTasks`.
- Denetim: `AuditSigningKeys`, `AuditLogs`; `ResourceAllocationAudit` ayrıca kaynak tahsis geçmişini tutar.

İlişki çizgileri kavramsal bağlantıları gösterir. Gerçek FK ve indeks varlığı canlı katalog ile doğrulanmalıdır. Aşama 1 denetiminde 49 FK, 38 check constraint, 45 unique index ve 3 filtered index ölçülmüştür; gereksinim dokümanı bulunmadığından sayısal tamlık uygunluğu kesinleştirilememiştir.
