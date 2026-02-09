SELECT
    id AS program_id,
    name AS program_name
FROM
    marketo.programs mp
where id in (
    --'3291', -- Beyond NA 2026
    '2576', -- Beyond EMEA 2025
    '1863', -- Beyond EMEA 2024
    '1116', --  Beyond NA 2024
    '2208' --Beyond NA 2025
)