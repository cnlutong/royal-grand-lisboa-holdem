use crate::types::{Card, Rank, Suit};

pub const RANKS: [Rank; 13] = [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14];

pub fn rank_to_char(rank: Rank) -> char {
    match rank {
        2 => '2',
        3 => '3',
        4 => '4',
        5 => '5',
        6 => '6',
        7 => '7',
        8 => '8',
        9 => '9',
        10 => 'T',
        11 => 'J',
        12 => 'Q',
        13 => 'K',
        14 => 'A',
        _ => '?',
    }
}

pub fn rank_to_label(rank: Rank) -> String {
    match rank {
        14 => "A".to_string(),
        13 => "K".to_string(),
        12 => "Q".to_string(),
        11 => "J".to_string(),
        10 => "10".to_string(),
        _ => rank.to_string(),
    }
}

pub fn make_card(rank: Rank, suit: Suit) -> Card {
    Card {
        suit,
        rank,
        id: format!("{}{}", rank_to_char(rank), suit.char()),
    }
}

pub fn parse_card(id: &str) -> Result<Card, String> {
    let chars: Vec<char> = id.chars().collect();
    if chars.len() != 2 {
        return Err(format!("Invalid card id: {id}"));
    }
    let rank = match chars[0].to_ascii_uppercase() {
        '2' => 2,
        '3' => 3,
        '4' => 4,
        '5' => 5,
        '6' => 6,
        '7' => 7,
        '8' => 8,
        '9' => 9,
        'T' => 10,
        'J' => 11,
        'Q' => 12,
        'K' => 13,
        'A' => 14,
        _ => return Err(format!("Invalid card id: {id}")),
    };
    let suit = match chars[1].to_ascii_lowercase() {
        's' => Suit::Spades,
        'h' => Suit::Hearts,
        'd' => Suit::Diamonds,
        'c' => Suit::Clubs,
        _ => return Err(format!("Invalid card id: {id}")),
    };
    Ok(make_card(rank, suit))
}

pub fn create_deck() -> Vec<Card> {
    let mut deck = Vec::with_capacity(52);
    for suit in Suit::ALL {
        for rank in RANKS {
            deck.push(make_card(rank, suit));
        }
    }
    deck
}

/// Fisher-Yates shuffle using caller-supplied unbiased random_int(max_exclusive)
pub fn shuffle_deck<F>(deck: &[Card], mut random_int: F) -> Vec<Card>
where
    F: FnMut(usize) -> usize,
{
    let mut copy = deck.to_vec();
    for i in (1..copy.len()).rev() {
        let j = random_int(i + 1);
        copy.swap(i, j);
    }
    copy
}
