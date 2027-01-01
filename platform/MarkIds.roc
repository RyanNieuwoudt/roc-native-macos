## Assign stable, deterministic `U32` identifiers to marks of a drawing.
##
## Equal marks inside the same bucket receive the same identifier, and adding or
## removing unrelated marks does not change existing identifiers. Safe to call
## directly on the page for moderate drawings; move large batches to a
## `Worker.task`.
MarkIds := [].{

	## Assign one `U32` id per element of `items` using deterministic hash-bucket
	## lookup (`O(N)` expected time).
	##
	## `identity` should return equal strings whenever `is_same` holds inside
	## the same `bucket`. Distinct marks that collide on `bucket` and `identity`
	## (or on their 32-bit hash) are disambiguated with `is_same` via linear
	## probing.
	assign : List(a), { bucket : a -> U32, is_same : (a, a -> Bool), identity : a -> Str } -> List(U32)
	assign = |items, { bucket, is_same, identity }| {
		count = items.len()
		if count == 0 {
			return []
		}

		var $buckets = List.with_capacity(count)
		var $taken = Dict.with_capacity(count)
		var $out = List.with_capacity(count)

		var $i = 0.U64
		while $i < count {
			item = items.get($i) ?? crash "MarkIds.assign: item index out of bounds"
			bucket_id = bucket(item)
			identity_text = identity(item)
			$buckets = $buckets.append(bucket_id)

			var $candidate = hash_bucket_and_identity(bucket_id, identity_text)
			var $probes = 0.U64
			var $assigned = $candidate
			var $done = Bool.False

			while !$done and $probes <= count {
				match $taken.get($candidate) {
					Err(_) => {
						$taken = $taken.insert($candidate, $i)
						$assigned = $candidate
						$done = Bool.True
					}
					Ok(rep_idx) => {
						rep_bucket = $buckets.get(rep_idx) ?? crash "MarkIds.assign: bucket index out of bounds"
						if rep_bucket == bucket_id {
							rep_item = items.get(rep_idx) ?? crash "MarkIds.assign: representative item index out of bounds"
							if is_same(rep_item, item) {
								$assigned = $candidate
								$done = Bool.True
							} else {
								$candidate = $candidate.plus_wrap(1)
								$probes = $probes + 1
							}
						} else {
							$candidate = $candidate.plus_wrap(1)
							$probes = $probes + 1
						}
					}
				}
			}

			$out = $out.append($assigned)
			$i = $i + 1
		}

		$out
	}
}

fnv_offset : U32
fnv_offset = 2166136261

fnv_prime : U32
fnv_prime = 16777619

hash_bucket_and_identity : U32, Str -> U32
hash_bucket_and_identity = |bucket_id, identity_text| {
	var $hash = fnv_offset
	$hash = $hash.bitwise_xor(bucket_id.to_u8_wrap().to_u32()).times_wrap(fnv_prime)
	$hash = $hash.bitwise_xor(bucket_id.shr_zf_wrap(8).to_u8_wrap().to_u32()).times_wrap(fnv_prime)
	$hash = $hash.bitwise_xor(bucket_id.shr_zf_wrap(16).to_u8_wrap().to_u32()).times_wrap(fnv_prime)
	$hash = $hash.bitwise_xor(bucket_id.shr_zf_wrap(24).to_u8_wrap().to_u32()).times_wrap(fnv_prime)
	# Separate bucket bytes from identity bytes so different splits cannot alias.
	$hash = $hash.bitwise_xor(0xFF).times_wrap(fnv_prime)
	for byte in identity_text.to_utf8() {
		$hash = $hash.bitwise_xor(byte.to_u32()).times_wrap(fnv_prime)
	}
	$hash
}

## Empty input returns an empty id list.
expect {
	empty : List({ bucket : U32, name : Str })
	empty = []
	MarkIds.assign(empty, { bucket: |m| m.bucket, is_same: |a, b| a == b, identity: |m| m.name }) == []
}

## Equal marks in the same bucket share an id; distinct marks or buckets differ.
expect {
	marks = [
		{ bucket: 1.U32, name: "a" },
		{ bucket: 1.U32, name: "b" },
		{ bucket: 1.U32, name: "a" },
		{ bucket: 2.U32, name: "a" },
	]
	ids = MarkIds.assign(marks, { bucket: |m| m.bucket, is_same: |a, b| a == b, identity: |m| m.name })
	match ids {
		[id0, id1, id2, id3] => id0 == id2 and id0 != id1 and id0 != id3 and id1 != id3
		_ => Bool.False
	}
}

## Forced collisions inside a bucket are disambiguated using is_same.
expect {
	marks = [
		{ bucket: 7.U32, value: "x" },
		{ bucket: 7.U32, value: "y" },
		{ bucket: 7.U32, value: "x" },
		{ bucket: 7.U32, value: "z" },
		{ bucket: 7.U32, value: "y" },
	]
	ids = MarkIds.assign(marks, { bucket: |m| m.bucket, is_same: |a, b| a.value == b.value, identity: |_| "same" })
	match ids {
		[id0, id1, id2, id3, id4] => id0 == id2 and id1 == id4 and id0 != id1 and id0 != id3 and id1 != id3
		_ => Bool.False
	}
}

## Adding unrelated marks does not alter an existing mark's assigned id.
expect {
	spec = { bucket: |m| m.bucket, is_same: |a, b| a == b, identity: |m| m.name }
	target = { bucket: 3.U32, name: "bar-01" }
	alone = MarkIds.assign([target], spec)
	with_others = MarkIds.assign([{ bucket: 9.U32, name: "other-a" }, target, { bucket: 4.U32, name: "other-b" }], spec)
	alone.get(0) == with_others.get(1)
}
