## Stable least-significant-byte radix sort over unsigned 64-bit keys, and an
## order-preserving key encoding for IEEE 754 `F64` values.
##
## Run [order] in a `Worker.task` when sorting user data so large collections
## stay off the UI thread.
Radix := [].{

	## Sort `items` in ascending order of `key_fn(item)`, preserving the input
	## order of elements whose keys are equal.
	##
	## Evaluates `key_fn` once per element and allocates a fixed number of work
	## buffers across the byte passes. Returns `items` unchanged when it has
	## fewer than two elements.
	order : List(a), (a -> U64) -> List(a)
	order = |items, key_fn| {
		count = items.len()
		if count <= 1 {
			return items
		}

		var $keys = List.with_capacity(count)
		var $src = List.with_capacity(count)
		var $i = 0.U64
		while $i < count {
			item = items.get($i) ?? crash "Radix.order: item index out of bounds"
			$keys = $keys.append(key_fn(item))
			$src = $src.append($i)
			$i = $i + 1
		}

		var $dst = List.repeat(0.U64, count)
		var $counts = List.repeat(0.U64, radix_base)
		var $offsets = List.repeat(0.U64, radix_base)

		var $shift = 0.U8
		while $shift < 64 {
			# Reset bucket counts in place.
			var $b = 0.U64
			while $b < radix_base {
				$counts = set_u64($counts, $b, 0)
				$b = $b + 1
			}

			# Histogram this byte across all keys, tracking the largest bucket.
			var $max_bucket = 0.U64
			var $p = 0.U64
			while $p < count {
				idx = $src.get($p) ?? crash "Radix.order: src index out of bounds"
				key = $keys.get(idx) ?? crash "Radix.order: key index out of bounds"
				bucket = key.shr_zf_wrap($shift).bitwise_and(radix_mask)
				next = ($counts.get(bucket) ?? crash "Radix.order: bucket count index out of bounds") + 1
				$counts = set_u64($counts, bucket, next)
				if next > $max_bucket {
					$max_bucket = next
				}
				$p = $p + 1
			}

			# Skip passes where every element falls in the same bucket.
			if $max_bucket < count {
				var $running = 0.U64
				$b = 0
				while $b < radix_base {
					bucket_count = $counts.get($b) ?? crash "Radix.order: bucket offset index out of bounds"
					$offsets = set_u64($offsets, $b, $running)
					$running = $running + bucket_count
					$b = $b + 1
				}

				# Forward scatter preserves relative order for equal bytes.
				$p = 0
				while $p < count {
					idx = $src.get($p) ?? crash "Radix.order: scatter src index out of bounds"
					key = $keys.get(idx) ?? crash "Radix.order: scatter key index out of bounds"
					bucket = key.shr_zf_wrap($shift).bitwise_and(radix_mask)
					dest = $offsets.get(bucket) ?? crash "Radix.order: offset index out of bounds"
					$dst = set_u64($dst, dest, idx)
					$offsets = set_u64($offsets, bucket, dest + 1)
					$p = $p + 1
				}

				prev = $src
				$src = $dst
				$dst = prev
			}

			$shift = $shift + 8
		}

		var $out = List.with_capacity(count)
		var $out_i = 0.U64
		while $out_i < count {
			idx = $src.get($out_i) ?? crash "Radix.order: gather index out of bounds"
			item = items.get(idx) ?? crash "Radix.order: gather item index out of bounds"
			$out = $out.append(item)
			$out_i = $out_i + 1
		}
		$out
	}

	## Encode an `F64` into a `U64` whose unsigned order defines a total order:
	##
	## - `-Inf < finite < +Inf < NaN`
	## - `-0.0` and `+0.0` both map to `0x8000000000000000`
	## - all `NaN` bit patterns map deterministically to `U64.highest`
	float : F64 -> U64
	float = |value| {
		bits = value.to_bits()
		if is_nan_bits(bits) {
			U64.highest
		} else if bits == 0 or bits == sign_bit {
			sign_bit
		} else if bits.bitwise_and(sign_bit) != 0 {
			bits.bitwise_xor(U64.highest)
		} else {
			bits.bitwise_xor(sign_bit)
		}
	}
}

radix_base : U64
radix_base = 256

radix_mask : U64
radix_mask = 255

sign_bit : U64
sign_bit = 0x8000000000000000

exp_mask : U64
exp_mask = 0x7FF0000000000000

mantissa_mask : U64
mantissa_mask = 0x000FFFFFFFFFFFFF

is_nan_bits : U64 -> Bool
is_nan_bits = |bits| bits.bitwise_and(exp_mask) == exp_mask and bits.bitwise_and(mantissa_mask) != 0

set_u64 : List(U64), U64, U64 -> List(U64)
set_u64 = |list, index, value| list.set(index, value) ?? crash "Radix.set_u64: index out of bounds"

## Empty and single-element lists are returned unchanged.
expect {
	empty : List(U64)
	empty = []
	Radix.order(empty, |x| x) == [] and Radix.order([42.U64], |x| x) == [42]
}

## Stability: elements with equal keys keep their original relative order.
expect {
	rows = [
		{ key: 2.U64, tag: "a" },
		{ key: 1.U64, tag: "b" },
		{ key: 2.U64, tag: "c" },
		{ key: 1.U64, tag: "d" },
		{ key: 0.U64, tag: "e" },
		{ key: 2.U64, tag: "f" },
	]
	Radix.order(rows, |r| r.key)
		== [
			{ key: 0.U64, tag: "e" },
			{ key: 1.U64, tag: "b" },
			{ key: 1.U64, tag: "d" },
			{ key: 2.U64, tag: "a" },
			{ key: 2.U64, tag: "c" },
			{ key: 2.U64, tag: "f" },
		]
}

## Full 64-bit unsigned key span orders byte passes from LSB to MSB.
expect {
	values = [U64.highest, 0x0100_0000_0000_0000, 0x0000_0000_0000_0100, 0, 0x00FF_FFFF_FFFF_FFFF, 1, 0x8000_0000_0000_0000]
	Radix.order(values, |v| v)
		== [0, 1, 0x0000_0000_0000_0100, 0x00FF_FFFF_FFFF_FFFF, 0x0100_0000_0000_0000, 0x8000_0000_0000_0000, U64.highest]
}

## Radix.float places -Inf < negative < -0 == +0 < positive < +Inf < NaN.
expect {
	neg_inf = F64.from_bits(0xFFF0000000000000)
	pos_inf = F64.from_bits(0x7FF0000000000000)
	neg_zero = F64.from_bits(0x8000000000000000)
	pos_zero = 0.0.F64
	qnan = F64.from_bits(0x7FF8000000000000)
	neg_nan = F64.from_bits(0xFFF8000000000042)
	zero_key = 0x8000000000000000.U64

	Radix.float(neg_zero) == zero_key
		and Radix.float(pos_zero) == zero_key
		and Radix.float(neg_inf) < Radix.float(-1000.5)
		and Radix.float(-1000.5) < Radix.float(-0.0001)
		and Radix.float(-0.0001) < zero_key
		and zero_key < Radix.float(0.0001)
		and Radix.float(0.0001) < Radix.float(1000.5)
		and Radix.float(1000.5) < Radix.float(pos_inf)
		and Radix.float(pos_inf) < Radix.float(qnan)
		and Radix.float(qnan) == Radix.float(neg_nan)
		and Radix.float(qnan) == U64.highest
}

## Sorting floats via Radix.float handles mixed signs, zeros, infinities, and NaN without crashing.
expect {
	neg_inf = F64.from_bits(0xFFF0000000000000)
	pos_inf = F64.from_bits(0x7FF0000000000000)
	nan_a = F64.from_bits(0x7FF8000000000001)
	nan_b = F64.from_bits(0xFFF8000000000002)
	neg_zero = F64.from_bits(0x8000000000000000)

	sorted = Radix.order(
		[
			{ v: nan_a, tag: "n1" },
			{ v: pos_inf, tag: "pi" },
			{ v: 1.5.F64, tag: "p" },
			{ v: neg_zero, tag: "nz" },
			{ v: 0.0.F64, tag: "pz" },
			{ v: -2.5.F64, tag: "m" },
			{ v: neg_inf, tag: "ni" },
			{ v: nan_b, tag: "n2" },
		],
		|item| Radix.float(item.v),
	)
	sorted.map(|item| item.tag) == ["ni", "m", "nz", "pz", "p", "pi", "n1", "n2"]
}
