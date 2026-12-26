use poker_core::*;
use serde_json::json;

fn host(room: &mut PokerRoom) -> InternalPlayer {
    room.add_player(
        AddPlayerParams {
            name: "P0".into(),
            avatar_id: Default::default(),
            character_id: Some(0),
            seat_index: Some(0),
            buy_in_amount: None,
            is_host: true,
            bot: None,
        },
        0,
    )
}

#[test]
fn character_is_not_random_and_survives_level_change() {
    let mut room =
        PokerRoom::new("654321".into(), RoomConfig::default(), Default::default()).with_seed(108);
    let owner = host(&mut room);
    let id = room
        .add_bot(&owner.id, Some(1), None, Some(&json!("character")), 0)
        .unwrap();
    let before = serde_json::to_value(room.get_snapshot_for(&owner.id)).unwrap();
    assert_eq!(before["seats"][1]["bot"]["styleSource"], "character");
    assert!(
        room.configure_bot(&owner.id, &id, Some(&json!("hard")), None, 0)
            .ok
    );
    let after = serde_json::to_value(room.get_snapshot_for(&owner.id)).unwrap();
    assert_eq!(after["seats"][1]["bot"]["styleSource"], "character");
    assert_eq!(
        after["seats"][1]["bot"]["style"],
        before["seats"][1]["bot"]["style"]
    );
    assert_eq!(after["seats"][1]["bot"]["level"], "hard");
}

#[test]
fn all_bindings_and_mood_decay_remain_bounded() {
    use rand::SeedableRng;
    use rand_chacha::ChaCha20Rng;
    let mut rng = ChaCha20Rng::seed_from_u64(793);
    for level in [BotLevel::Easy, BotLevel::Normal, BotLevel::Hard] {
        for id in 0..7 {
            let mut bot = create_character_style(level, id, &mut rng).unwrap();
            assert_eq!(profile_of(&bot).style_source, BotStyleSource::Character);
            assert_eq!(profile_of(&bot).level, level);
            mark_bot_hand_start(&mut bot, 2400);
            update_bot_mood(&mut bot, 1200, 20, &mut rng);
            let start = bot.mood.tilt;
            assert!(start > 0.0 && start <= 1.0);
            for _ in 0..8 {
                let last = bot.mood.tilt;
                mark_bot_hand_start(&mut bot, 1200);
                update_bot_mood(&mut bot, 1200, 20, &mut rng);
                assert!(bot.mood.tilt < last && bot.mood.tilt >= 0.);
            }
            assert!(bot.mood.tilt < 0.1);
            println!(
                "{level:?} id={id} tilt after loss={start:.3}, after 8 neutral hands={:.4}",
                bot.mood.tilt
            );
        }
        for id in [7, 99, 255] {
            assert!(create_character_style(level, id, &mut rng).is_none());
        }
    }
}
