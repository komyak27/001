-- FjordTek supportsystem
-- T-SQL for SQL Server. Bygget fra ER-diagrammet i fjordtek.dbml.
-- Rekkefølge: database, tabeller, testdata, spørringer, kontrollert UPDATE.

CREATE DATABASE FjordTekDB;
GO
USE FjordTekDB;
GO

-- 1. Tabeller ---------------------------------------------------------------

CREATE TABLE Kunde (
    KundeID   INT IDENTITY(1,1) PRIMARY KEY,
    Navn      NVARCHAR(100) NOT NULL,
    Epost     NVARCHAR(255) NOT NULL UNIQUE,
    Telefon   VARCHAR(20)   NULL
);

CREATE TABLE Ansatt (
    AnsattID  INT IDENTITY(1,1) PRIMARY KEY,
    Navn      NVARCHAR(100) NOT NULL,
    Avdeling  NVARCHAR(50)  NOT NULL,
    Epost     NVARCHAR(255) NOT NULL UNIQUE
);

CREATE TABLE Sak (
    SakID       INT IDENTITY(1,1) PRIMARY KEY,
    Tittel      NVARCHAR(150) NOT NULL,
    Beskrivelse NVARCHAR(MAX) NULL,
    Status      NVARCHAR(20)  NOT NULL DEFAULT N'Åpen'
                CHECK (Status IN (N'Åpen', N'Under arbeid', N'Lukket')),
    Opprettet   DATE          NOT NULL DEFAULT CAST(GETDATE() AS DATE),
    KundeID     INT NOT NULL REFERENCES Kunde(KundeID),   -- hver sak tilhører én kunde
    AnsattID    INT NULL     REFERENCES Ansatt(AnsattID)  -- ansvarlig ansatt, tom til saken blir tildelt
);

-- Utvidet nivå: flere ansatte kan samarbeide om samme sak (M:M med koblingstabell)
CREATE TABLE SakSamarbeid (
    SakID     INT NOT NULL REFERENCES Sak(SakID),
    AnsattID  INT NOT NULL REFERENCES Ansatt(AnsattID),
    LagtTil   DATE NOT NULL DEFAULT CAST(GETDATE() AS DATE),
    PRIMARY KEY (SakID, AnsattID)
);
GO

-- 2. Testdata (oppdiktede personer) -----------------------------------------

INSERT INTO Kunde (Navn, Epost, Telefon) VALUES
    (N'Nordlys Regnskap AS', N'post@nordlys-regnskap.example', '22 33 44 55'),
    (N'Kari Berg',           N'kari.berg@example.no',          '912 34 567'),
    (N'Fjellsport Bergen',   N'it@fjellsport.example',         NULL),
    (N'Ola Hansen',          N'ola.hansen@example.no',         '934 56 789');

INSERT INTO Ansatt (Navn, Avdeling, Epost) VALUES
    (N'Ingrid Solheim', N'Support',      N'ingrid.solheim@fjordtek.example'),
    (N'Magnus Lie',     N'Support',      N'magnus.lie@fjordtek.example'),
    (N'Sara Ahmed',     N'Drift',        N'sara.ahmed@fjordtek.example');

INSERT INTO Sak (Tittel, Beskrivelse, Status, Opprettet, KundeID, AnsattID) VALUES
    (N'Får ikke logget inn',       N'Passordet blir ikke godtatt etter bytte.', N'Åpen',         '2026-12-01', 1, 1),
    (N'Skriveren svarer ikke',     N'Nettverksskriver i 2. etasje er offline.', N'Under arbeid', '2026-12-03', 1, 3),
    (N'Ny bruker til regnskap',    N'Ny ansatt starter 1. januar.',             N'Lukket',       '2026-11-20', 1, 2),
    (N'E-post kommer ikke frem',   N'Kunder får ikke svar fra oss.',            N'Åpen',         '2026-12-10', 2, NULL),
    (N'Treg Wi-Fi i butikken',     NULL,                                        N'Åpen',         '2026-12-12', 3, 2),
    (N'Lisens for Office utløper', N'Gjelder 5 lisenser.',                      N'Lukket',       '2026-11-28', 4, 1);

INSERT INTO SakSamarbeid (SakID, AnsattID, LagtTil) VALUES
    (2, 1, '2026-12-04'),   -- Ingrid hjelper Sara med skriversaken
    (5, 3, '2026-12-13');   -- Sara hjelper Magnus med Wi-Fi-saken
GO

-- 3. Spørringer -------------------------------------------------------------

-- 3.1 SELECT: alle kunder
SELECT * FROM Kunde;

-- 3.2 SELECT med WHERE: alle åpne saker
SELECT SakID, Tittel, Opprettet FROM Sak WHERE Status = N'Åpen';

-- 3.3 INNER JOIN: saker med kundenavn (Sak.KundeID = Kunde.KundeID)
SELECT s.SakID, s.Tittel, s.Status, k.Navn AS Kunde
FROM Sak AS s
INNER JOIN Kunde AS k ON k.KundeID = s.KundeID
ORDER BY s.SakID;

-- 3.4 Kravet «vis alle åpne saker for en bestemt kunde»
SELECT s.SakID, s.Tittel, s.Opprettet
FROM Sak AS s
INNER JOIN Kunde AS k ON k.KundeID = s.KundeID
WHERE k.Navn = N'Nordlys Regnskap AS' AND s.Status <> N'Lukket';

-- 3.5 Kravet «vis hvilken ansatt som behandler en bestemt sak»
-- LEFT JOIN, fordi en ny sak kan være uten ansatt
SELECT s.SakID, s.Tittel, a.Navn AS Ansatt, a.Avdeling
FROM Sak AS s
LEFT JOIN Ansatt AS a ON a.AnsattID = s.AnsattID
WHERE s.SakID IN (2, 4);

-- 3.6 Utvidet: alle som jobber med sak 2, ansvarlig og samarbeid (M:M)
SELECT a.Navn, N'Ansvarlig' AS Rolle
FROM Sak AS s INNER JOIN Ansatt AS a ON a.AnsattID = s.AnsattID
WHERE s.SakID = 2
UNION ALL
SELECT a.Navn, N'Samarbeid'
FROM SakSamarbeid AS ss INNER JOIN Ansatt AS a ON a.AnsattID = ss.AnsattID
WHERE ss.SakID = 2;

-- 3.7 Antall saker per kunde (kunde med flere saker)
SELECT k.Navn, COUNT(*) AS AntallSaker
FROM Kunde AS k INNER JOIN Sak AS s ON s.KundeID = k.KundeID
GROUP BY k.Navn
ORDER BY AntallSaker DESC;
GO

-- 4. Kontrollert UPDATE: SELECT, UPDATE med WHERE, SELECT igjen -------------

SELECT SakID, Tittel, Status, AnsattID FROM Sak WHERE SakID = 4;

UPDATE Sak
SET AnsattID = 2, Status = N'Under arbeid'
WHERE SakID = 4;

SELECT SakID, Tittel, Status, AnsattID FROM Sak WHERE SakID = 4;
GO

-- 5. Test av fremmednøkkel: skal FEILE, kunde 99 finnes ikke --------------
INSERT INTO Sak (Tittel, KundeID) VALUES (N'Sak uten kunde', 99);
GO

-- 6. Tilgang (krever AD, ikke kjørt): bare lese og skrive, ikke db_owner ----
-- CREATE LOGIN [DITTDOMENE\GG-FjordTek-Database] FROM WINDOWS;
-- CREATE USER  [DITTDOMENE\GG-FjordTek-Database] FOR LOGIN [DITTDOMENE\GG-FjordTek-Database];
-- ALTER ROLE db_datareader ADD MEMBER [DITTDOMENE\GG-FjordTek-Database];
-- ALTER ROLE db_datawriter ADD MEMBER [DITTDOMENE\GG-FjordTek-Database];
