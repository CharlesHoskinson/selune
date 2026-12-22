//! Run the shared public verification corpus on a real worker.
//! stdin is tab-separated text produced by bindings/rust/conformance.sh.
use silverfire::{MtPoolLimits, MtVerifyItem, Profile, Silverfire, VerifyOutcome};
use std::{
    error::Error,
    io::{self, BufRead},
};

fn hex(s: &str) -> Result<Vec<u8>, Box<dyn Error>> {
    if !s.is_ascii() || !s.len().is_multiple_of(2) {
        return Err("invalid hex length or encoding".into());
    }
    (0..s.len())
        .step_by(2)
        .map(|i| Ok(u8::from_str_radix(&s[i..i + 2], 16)?))
        .collect()
}

fn main() -> Result<(), Box<dyn Error>> {
    let path = std::env::args_os()
        .nth(1)
        .ok_or("expected absolute worker path")?;
    let client = Silverfire::open(path)?;
    let info = client.build_info()?;
    println!(
        "Worker {} on {} ({})",
        info.version, info.target, info.protocol
    );
    let mut hashes = 0;
    let mut cases = Vec::new();
    let mut coverage = [[false; 3]; 3];
    for line in io::stdin().lock().lines() {
        let line = line?;
        let fields: Vec<_> = line.split('\t').collect();
        match fields.as_slice() {
            ["sha256", id, msg, expected] => {
                if client.sha256(&hex(msg)?)?.as_slice() != hex(expected)? {
                    return Err(format!("SHA-256 mismatch on {id}").into());
                }
                hashes += 1;
            }
            ["ecdsa", id, tag, key, digest, sig, code] => {
                let profile = match *tag {
                    "1" => Profile::Secp256k1Cip49,
                    "2" => Profile::Secp256k1BitcoinDer,
                    "3" => Profile::P256Der,
                    _ => return Err("unknown profile".into()),
                };
                let expected = match *code {
                    "0" => VerifyOutcome::Valid,
                    "1" => VerifyOutcome::InvalidSignature,
                    "2" => VerifyOutcome::MalformedInput,
                    _ => return Err("unknown outcome".into()),
                };
                let (key, digest, sig) = (hex(key)?, hex(digest)?, hex(sig)?);
                // Exercise the deliberately short digest through the slice API.
                let outcome = match digest.as_slice().try_into() {
                    Ok(d) => client.verify(profile, &key, d, &sig)?,
                    Err(_) => client
                        .context()
                        .ecdsa_verify(profile, &key, &digest, &sig)?,
                };
                if outcome != expected {
                    return Err(format!("{id}: expected {expected:?}, got {outcome:?}").into());
                }
                coverage[tag.parse::<usize>()? - 1][code.parse::<usize>()?] = true;
                cases.push((profile, key, digest, sig, expected));
            }
            _ => return Err("malformed vector".into()),
        }
    }
    if hashes != 5 || cases.len() != 38 || coverage != [[true; 3]; 3] {
        return Err("incomplete conformance corpus".into());
    }
    let pool = client.open_pool(MtPoolLimits::new(2))?;
    let items: Vec<_> = cases
        .iter()
        .map(|(p, k, d, s, _)| match d.as_slice().try_into() {
            Ok(digest) => Silverfire::batch_item(*p, k, digest, s),
            Err(_) => MtVerifyItem {
                profile: *p,
                pubkey: k,
                input: d,
                signature: s,
            },
        })
        .collect();
    let (outcomes, receipt) = pool.verify_batch(1, &items)?;
    if receipt.batch_id != 1
        || receipt.item_count as usize != items.len()
        || !outcomes.iter().copied().eq(cases.iter().map(|case| case.4))
    {
        return Err("batch receipt or outcomes differ".into());
    }
    pool.close()?;
    client.close()?;
    println!("Verified {hashes} SHA-256 and {} ECDSA vectors, single and batch, all 9 profile/outcome pairs", cases.len());
    Ok(())
}
