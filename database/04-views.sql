-- Vues d'analyse, à exécuter après 01-schema.sql et 02-data.sql.
-- Elles NE MODIFIENT PAS les données : elles exposent les anomalies documentées
-- dans docs/VALIDATION.md avec des règles explicites, utilisables dans Power BI.
USE afcon_2025_demo;

-- Matchs avec noms d'équipes, stade et résultat.
-- LEFT JOIN : les 9 matchs sans stade restent visibles (stade « Non renseigné »).
CREATE OR REPLACE VIEW vw_matches AS
SELECT m.match_id,
       d.full_date,
       m.tournament_phase,
       ht.team_name AS home_team,
       awt.team_name AS away_team,
       m.home_goals,
       m.away_goals,
       m.total_goals,
       CASE WHEN m.home_goals > m.away_goals THEN 'Victoire domicile'
            WHEN m.home_goals < m.away_goals THEN 'Victoire extérieur'
            ELSE 'Nul (temps réglementaire)' END AS result,
       COALESCE(s.stadium_name, 'Non renseigné') AS stadium_name,
       s.city,
       m.attendance,
       (m.stadium_id IS NULL) AS stadium_missing
FROM fact_matches m
LEFT JOIN dim_date d     ON d.date_id = m.date_id
LEFT JOIN dim_team ht    ON ht.team_id = m.home_team_id
LEFT JOIN dim_team awt   ON awt.team_id = m.away_team_id
LEFT JOIN dim_stadium s  ON s.stadium_id = m.stadium_id;

-- Bilan par équipe recalculé à partir des matchs.
-- Le CSV teams-2025-to-2025-stats.csv étant une copie du CSV des matchs,
-- cette vue fournit des statistiques d'équipe traçables.
CREATE OR REPLACE VIEW vw_team_summary AS
SELECT t.team_id,
       t.team_name,
       t.group_name,
       COUNT(x.match_id)                         AS matches_played,
       COALESCE(SUM(x.goals_for > x.goals_against), 0)  AS wins,
       COALESCE(SUM(x.goals_for = x.goals_against), 0)  AS draws,
       COALESCE(SUM(x.goals_for < x.goals_against), 0)  AS losses,
       COALESCE(SUM(x.goals_for), 0)             AS goals_for,
       COALESCE(SUM(x.goals_against), 0)         AS goals_against,
       COALESCE(SUM(x.goals_for - x.goals_against), 0) AS goal_difference
FROM dim_team t
LEFT JOIN (
    SELECT match_id, home_team_id AS team_id, home_goals AS goals_for, away_goals AS goals_against
    FROM fact_matches
    UNION ALL
    SELECT match_id, away_team_id, away_goals, home_goals
    FROM fact_matches
) x ON x.team_id = t.team_id
GROUP BY t.team_id, t.team_name, t.group_name;

-- Statistiques joueurs avec équipe résolue.
-- team_id manquant dans le fait (73 lignes) : repli sur dim_player.team_id,
-- signalé par team_source pour rester transparent.
CREATE OR REPLACE VIEW vw_player_stats AS
SELECT f.stat_id,
       f.player_id,
       p.player_name,
       p.position,
       p.age,
       (p.age < 15 OR p.age > 45) AS age_outlier,
       COALESCE(f.team_id, p.team_id) AS team_id,
       t.team_name,
       CASE WHEN f.team_id IS NOT NULL THEN 'fait'
            WHEN p.team_id IS NOT NULL THEN 'dimension joueur'
            ELSE 'inconnue' END AS team_source,
       f.minutes_played,
       f.goals,
       f.assists,
       f.shots,
       f.shots_on_target,
       f.yellow_cards,
       f.red_cards,
       f.rating
FROM fact_player_stats f
LEFT JOIN dim_player p ON p.player_id = f.player_id
LEFT JOIN dim_team t   ON t.team_id = COALESCE(f.team_id, p.team_id);
