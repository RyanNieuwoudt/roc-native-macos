## Validated vector geometry for `Canvas` drawings and maps, with bounds,
## SVG path parsing, compact binary serialization, and viewport arithmetic in
## points.
##
## Every constructor validates that features are non-empty, coordinates are
## finite (`-0.0` normalized to `0.0`), and total vertices do not exceed
## [max_vertices]. Run [build] and [from_bytes] in a `Worker.task` for large
## assets; [viewport_for_bounds] is cheap enough for the page.
Geometry :: {
	features : List(Feature),
	bounds : WorldRect,
	vertex_count : U64,
}.{

	## A 2D point in world coordinates (mapped to points when drawn on a `Canvas`).
	Point : { x : F64, y : F64 }

	## Axis-aligned bounding rectangle covering all vertices of a [Geometry].
	WorldRect : { min_x : F64, min_y : F64, max_x : F64, max_y : F64 }

	## A vector shape stored inside a [Feature].
	Shape : [Points(List(Point)), Polyline(List(Point)), Polygon(List(Point))]

	## A named vector shape.
	Feature : { id : Str, shape : Shape }

	## An SVG path feature to parse into validated [Geometry] with [from_svg].
	SvgFeature : { id : Str, path : Str }

	## Inputs for [viewport_for_bounds]. `width`, `height`, and `padding` are
	## measured in points on a `Canvas`.
	ViewportBoundsProps : {
		bounds : WorldRect,
		width : F64,
		height : F64,
		padding : F64,
		min_zoom : F64,
		max_zoom : F64,
	}

	## A camera center and zoom level in points for a `Canvas` viewport.
	Viewport : {
		center_x : F64,
		center_y : F64,
		zoom : F64,
		width : F64,
		height : F64,
	}

	## Errors returned when constructing or decoding [Geometry].
	Error : [
		EmptyFeatures,
		NonFiniteCoordinate,
		InvalidSvgPath(Str),
		CorruptBytes,
		TooManyVertices({ limit : U64 }),
	]

	## Maximum total vertices permitted inside a single [Geometry].
	max_vertices : U64
	max_vertices = 1_000_000

	## Validate `features` and compute their bounding box and vertex count.
	build : List(Feature) -> Try(Geometry, Error)
	build = |raw_features| {
		if raw_features.is_empty() {
			return Err(EmptyFeatures)
		}

		var $out = List.with_capacity(raw_features.len())
		var $total = 0.U64
		var $has_point = Bool.False
		var $min_x = 0.0.F64
		var $min_y = 0.0.F64
		var $max_x = 0.0.F64
		var $max_y = 0.0.F64

		for feature in raw_features {
			raw_points = shape_points(feature.shape)
			if raw_points.is_empty() {
				return Err(EmptyFeatures)
			}
			if raw_points.len() > max_vertices - $total {
				return Err(TooManyVertices({ limit: max_vertices }))
			}

			var $clean_points = List.with_capacity(raw_points.len())
			for pt in raw_points {
				if !pt.x.is_finite() or !pt.y.is_finite() {
					return Err(NonFiniteCoordinate)
				}
				nx = normalize_zero(pt.x)
				ny = normalize_zero(pt.y)
				if !$has_point {
					$min_x = nx
					$max_x = nx
					$min_y = ny
					$max_y = ny
					$has_point = Bool.True
				} else {
					if nx < $min_x {
						$min_x = nx
					}
					if nx > $max_x {
						$max_x = nx
					}
					if ny < $min_y {
						$min_y = ny
					}
					if ny > $max_y {
						$max_y = ny
					}
				}
				$clean_points = $clean_points.append({ x: nx, y: ny })
			}

			$total = $total + $clean_points.len()
			$out = $out.append({ id: feature.id, shape: with_points(feature.shape, $clean_points) })
		}

		if !$has_point {
			return Err(EmptyFeatures)
		}

		Ok(
			Geometry.(
				{
					features: $out,
					bounds: { min_x: $min_x, min_y: $min_y, max_x: $max_x, max_y: $max_y },
					vertex_count: $total,
				},
			),
		)
	}

	## Parse SVG path strings into validated [Geometry] in linear time over the
	## path bytes. Supports `M`, `m`, `L`, `l`, `H`, `h`, `V`, `v`, `Z`, and `z`.
	from_svg : List(SvgFeature) -> Try(Geometry, Error)
	from_svg = |svg_features| {
		if svg_features.is_empty() {
			return Err(EmptyFeatures)
		}

		var $features = List.with_capacity(svg_features.len())
		var $total = 0.U64
		var $has_point = Bool.False
		var $min_x = 0.0.F64
		var $min_y = 0.0.F64
		var $max_x = 0.0.F64
		var $max_y = 0.0.F64

		for svg in svg_features {
			parsed = parse_svg_path(svg.id, svg.path, max_vertices - $total)?
			if parsed.is_empty() {
				return Err(InvalidSvgPath("SVG path for \"${svg.id}\" produced no commands."))
			}
			for feature in parsed {
				pts = shape_points(feature.shape)
				$total = $total + pts.len()
				for pt in pts {
					if !$has_point {
						$min_x = pt.x
						$max_x = pt.x
						$min_y = pt.y
						$max_y = pt.y
						$has_point = Bool.True
					} else {
						if pt.x < $min_x {
							$min_x = pt.x
						}
						if pt.x > $max_x {
							$max_x = pt.x
						}
						if pt.y < $min_y {
							$min_y = pt.y
						}
						if pt.y > $max_y {
							$max_y = pt.y
						}
					}
				}
				$features = $features.append(feature)
			}
		}

		if !$has_point {
			return Err(EmptyFeatures)
		}

		Ok(
			Geometry.(
				{
					features: $features,
					bounds: { min_x: $min_x, min_y: $min_y, max_x: $max_x, max_y: $max_y },
					vertex_count: $total,
				},
			),
		)
	}

	## Serialize a [Geometry] into compact little-endian bytes for asset storage.
	to_bytes : Geometry -> List(U8)
	to_bytes = |Geometry.({ features: list, vertex_count: count, .. })| {
		var $id_bytes_total = 0.U64
		for feature in list {
			$id_bytes_total = $id_bytes_total + feature.id.count_utf8_bytes()
		}
		var $bytes = List.with_capacity(9 + list.len() * 9 + $id_bytes_total + count * 16)
		# Magic "RGEO" + format version 1.
		$bytes = $bytes.append(82).append(71).append(69).append(79).append(1)
		$bytes = put_u32($bytes, list.len().to_u32_wrap())
		for feature in list {
			id_bytes = feature.id.to_utf8()
			$bytes = put_u32($bytes, id_bytes.len().to_u32_wrap())
			for b in id_bytes {
				$bytes = $bytes.append(b)
			}
			kind : U8
			kind = match feature.shape {
				Points(_) => 0
				Polyline(_) => 1
				Polygon(_) => 2
			}
			$bytes = $bytes.append(kind)
			pts = shape_points(feature.shape)
			$bytes = put_u32($bytes, pts.len().to_u32_wrap())
			for pt in pts {
				$bytes = put_u64($bytes, pt.x.to_bits())
				$bytes = put_u64($bytes, pt.y.to_bits())
			}
		}
		$bytes
	}

	## Decode bytes written by [to_bytes]. Rejects truncated inputs, unknown
	## magic or version bytes, trailing bytes, invalid UTF-8, non-finite
	## coordinates, and vertex counts above [max_vertices].
	from_bytes : List(U8) -> Try(Geometry, Error)
	from_bytes = |bytes| {
		len = bytes.len()
		if len < 9 {
			return Err(CorruptBytes)
		}
		match bytes {
			[82, 71, 69, 79, 1, ..] => {}
			_ => return Err(CorruptBytes)
		}

		feature_count = (get_u32(bytes, 5)?).to_u64()
		var $pos = 9.U64
		if feature_count == 0 or feature_count > (len - $pos) // 9 {
			return Err(CorruptBytes)
		}

		var $features = List.with_capacity(feature_count)
		var $total = 0.U64
		var $has_point = Bool.False
		var $min_x = 0.0.F64
		var $min_y = 0.0.F64
		var $max_x = 0.0.F64
		var $max_y = 0.0.F64

		var $fi = 0.U64
		while $fi < feature_count {
			if len - $pos < 4 {
				return Err(CorruptBytes)
			}
			id_len = (get_u32(bytes, $pos)?).to_u64()
			$pos = $pos + 4
			if id_len > len - $pos {
				return Err(CorruptBytes)
			}
			id = Str.from_utf8(bytes.sublist({ start: $pos, len: id_len })) ? |_| CorruptBytes
			$pos = $pos + id_len

			if len - $pos < 5 {
				return Err(CorruptBytes)
			}
			kind = bytes.get($pos) ?? crash "Geometry.from_bytes: kind index out of bounds"
			$pos = $pos + 1
			vcount = (get_u32(bytes, $pos)?).to_u64()
			$pos = $pos + 4

			if kind > 2 or vcount == 0 {
				return Err(CorruptBytes)
			}
			# Verify byte length before checking vertex limit so corrupt length prefixes yield CorruptBytes.
			if vcount > (len - $pos) // 16 {
				return Err(CorruptBytes)
			}
			if vcount > max_vertices - $total {
				return Err(TooManyVertices({ limit: max_vertices }))
			}

			var $pts = List.with_capacity(vcount)
			var $vi = 0.U64
			while $vi < vcount {
				raw_x = F64.from_bits(get_u64(bytes, $pos)?)
				raw_y = F64.from_bits(get_u64(bytes, $pos + 8)?)
				$pos = $pos + 16
				if !raw_x.is_finite() or !raw_y.is_finite() {
					return Err(NonFiniteCoordinate)
				}
				nx = normalize_zero(raw_x)
				ny = normalize_zero(raw_y)
				if !$has_point {
					$min_x = nx
					$max_x = nx
					$min_y = ny
					$max_y = ny
					$has_point = Bool.True
				} else {
					if nx < $min_x {
						$min_x = nx
					}
					if nx > $max_x {
						$max_x = nx
					}
					if ny < $min_y {
						$min_y = ny
					}
					if ny > $max_y {
						$max_y = ny
					}
				}
				$pts = $pts.append({ x: nx, y: ny })
				$vi = $vi + 1
			}

			$total = $total + vcount
			shape = match kind {
				0 => Points($pts)
				1 => Polyline($pts)
				_ => Polygon($pts)
			}
			$features = $features.append({ id, shape })
			$fi = $fi + 1
		}

		if $pos != len or !$has_point {
			return Err(CorruptBytes)
		}

		Ok(
			Geometry.(
				{
					features: $features,
					bounds: { min_x: $min_x, min_y: $min_y, max_x: $max_x, max_y: $max_y },
					vertex_count: $total,
				},
			),
		)
	}

	## The axis-aligned bounds enclosing every vertex in the geometry.
	bounds : Geometry -> WorldRect
	bounds = |Geometry.({ bounds: rect, .. })| rect

	## The validated features in input order.
	features : Geometry -> List(Feature)
	features = |Geometry.({ features: list, .. })| list

	## The total number of vertices across all features.
	vertex_count : Geometry -> U64
	vertex_count = |Geometry.({ vertex_count: count, .. })| count

	## Compute a viewport centered on `bounds` with zoom clamped inside
	## `[min_zoom, max_zoom]`. Degenerate zero-width, zero-height, or
	## point bounds always produce a finite clamped zoom.
	viewport_for_bounds : ViewportBoundsProps -> Viewport
	viewport_for_bounds = |{ bounds: rect, width, height, padding, min_zoom, max_zoom }| {
		(low_zoom, high_zoom) = match (min_zoom.is_finite(), max_zoom.is_finite()) {
			(Bool.True, Bool.True) => if (min_zoom <= max_zoom) (min_zoom, max_zoom) else (max_zoom, min_zoom)
			(Bool.True, Bool.False) => (min_zoom, min_zoom)
			(Bool.False, Bool.True) => (max_zoom, max_zoom)
			(Bool.False, Bool.False) => (1.0, 1.0)
		}

		safe_w = if (width.is_finite() and width > 0.0) width else 0.0
		safe_h = if (height.is_finite() and height > 0.0) height else 0.0
		safe_pad = if (padding.is_finite() and padding > 0.0) padding else 0.0
		inner_w = (safe_w - safe_pad * 2.0).max(0.0)
		inner_h = (safe_h - safe_pad * 2.0).max(0.0)

		raw_cx = if (rect.min_x.is_finite() and rect.max_x.is_finite()) rect.min_x * 0.5 + rect.max_x * 0.5 else 0.0
		raw_cy = if (rect.min_y.is_finite() and rect.max_y.is_finite()) rect.min_y * 0.5 + rect.max_y * 0.5 else 0.0
		center_x = normalize_zero(if (raw_cx.is_finite()) raw_cx else 0.0)
		center_y = normalize_zero(if (raw_cy.is_finite()) raw_cy else 0.0)

		span_x = (rect.max_x - rect.min_x).abs()
		span_y = (rect.max_y - rect.min_y).abs()
		zx_ok = span_x.is_finite() and span_x > 0.0 and inner_w > 0.0
		zy_ok = span_y.is_finite() and span_y > 0.0 and inner_h > 0.0

		raw_zoom = match (zx_ok, zy_ok) {
			(Bool.True, Bool.True) => (inner_w / span_x).min(inner_h / span_y)
			(Bool.True, Bool.False) => inner_w / span_x
			(Bool.False, Bool.True) => inner_h / span_y
			(Bool.False, Bool.False) => 1.0
		}

		finite_zoom = if (raw_zoom.is_finite()) raw_zoom else high_zoom
		zoom = finite_zoom.max(low_zoom).min(high_zoom)

		{ center_x, center_y, zoom, width: safe_w, height: safe_h }
	}

	## Lazily iterate validated features with an exact size hint.
	iter : Geometry -> Iter(Feature)
	iter = |Geometry.({ features: list, .. })| {
		count = list.len()
		Iter.custom(
			0.U64,
			Ok(count),
			|index|
				if index >= count {
					Err(NoMore)
				} else {
					match list.get(index) {
						Ok(feature) => Ok((feature, index + 1))
						Err(_) => Err(NoMore)
					}
				},
		)
	}

	## Concise summary for `inspect` and `dbg`.
	to_inspect : Geometry -> Str
	to_inspect = |Geometry.({ features: list, bounds: rect, vertex_count: count })|
		"Geometry(${list.len().to_str()} features, ${count.to_str()} vertices, [${rect.min_x.to_str()}, ${rect.min_y.to_str()} .. ${rect.max_x.to_str()}, ${rect.max_y.to_str()}])"

	is_eq : _
}

normalize_zero : F64 -> F64
normalize_zero = |x| if (x == 0.0) 0.0 else x

shape_points : Geometry.Shape -> List(Geometry.Point)
shape_points = |shape| match shape {
	Points(pts) | Polyline(pts) | Polygon(pts) => pts
}

with_points : Geometry.Shape, List(Geometry.Point) -> Geometry.Shape
with_points = |shape, pts| match shape {
	Points(_) => Points(pts)
	Polyline(_) => Polyline(pts)
	Polygon(_) => Polygon(pts)
}

put_u32 : List(U8), U32 -> List(U8)
put_u32 = |bytes, value|
	bytes
		.append(value.to_u8_wrap())
		.append(value.shr_zf_wrap(8).to_u8_wrap())
		.append(value.shr_zf_wrap(16).to_u8_wrap())
		.append(value.shr_zf_wrap(24).to_u8_wrap())

put_u64 : List(U8), U64 -> List(U8)
put_u64 = |bytes, value|
	put_u32(put_u32(bytes, value.to_u32_wrap()), value.shr_zf_wrap(32).to_u32_wrap())

get_u32 : List(U8), U64 -> Try(U32, Geometry.Error)
get_u32 = |bytes, at|
	if at + 4 > bytes.len() {
		Err(CorruptBytes)
	} else {
		b0 = (bytes.get(at) ?? crash "Geometry.get_u32: byte 0 out of bounds").to_u32()
		b1 = (bytes.get(at + 1) ?? crash "Geometry.get_u32: byte 1 out of bounds").to_u32()
		b2 = (bytes.get(at + 2) ?? crash "Geometry.get_u32: byte 2 out of bounds").to_u32()
		b3 = (bytes.get(at + 3) ?? crash "Geometry.get_u32: byte 3 out of bounds").to_u32()
		Ok(b0.bitwise_or(b1.shl_wrap(8)).bitwise_or(b2.shl_wrap(16)).bitwise_or(b3.shl_wrap(24)))
	}

get_u64 : List(U8), U64 -> Try(U64, Geometry.Error)
get_u64 = |bytes, at| {
	low = (get_u32(bytes, at)?).to_u64()
	high = (get_u32(bytes, at + 4)?).to_u64()
	Ok(low.bitwise_or(high.shl_wrap(32)))
}

is_svg_sep : U8 -> Bool
is_svg_sep = |b| b == ' ' or b == '\t' or b == '\r' or b == '\n' or b == ','

is_svg_cmd : U8 -> Bool
is_svg_cmd = |b| (b >= 'A' and b <= 'Z') or (b >= 'a' and b <= 'z')

is_digit : U8 -> Bool
is_digit = |b| b >= '0' and b <= '9'

skip_svg_seps : List(U8), U64 -> U64
skip_svg_seps = |bytes, start| {
	var $pos = start
	while $pos < bytes.len() {
		b = bytes.get($pos) ?? crash "Geometry.skip_svg_seps: index out of bounds"
		if is_svg_sep(b) {
			$pos = $pos + 1
		} else {
			return $pos
		}
	}
	$pos
}

# Read one SVG floating-point number starting at `start` after skipping separators.
read_svg_num : List(U8), U64 -> Try({ value : F64, next : U64 }, Geometry.Error)
read_svg_num = |bytes, start| {
	len = bytes.len()
	var $pos = skip_svg_seps(bytes, start)
	num_start = $pos
	if $pos >= len {
		return Err(InvalidSvgPath("Expected coordinate number."))
	}

	first = bytes.get($pos) ?? crash "Geometry.read_svg_num: sign index out of bounds"
	if first == '+' or first == '-' {
		$pos = $pos + 1
	}

	var $digits = 0.U64
	while $pos < len and is_digit(bytes.get($pos) ?? crash "Geometry.read_svg_num: integer digit out of bounds") {
		$digits = $digits + 1
		$pos = $pos + 1
	}

	if $pos < len and (bytes.get($pos) ?? crash "Geometry.read_svg_num: dot index out of bounds") == '.' {
		$pos = $pos + 1
		while $pos < len and is_digit(bytes.get($pos) ?? crash "Geometry.read_svg_num: fraction digit out of bounds") {
			$digits = $digits + 1
			$pos = $pos + 1
		}
	}

	if $digits == 0 {
		return Err(InvalidSvgPath("Invalid coordinate number."))
	}

	if $pos < len {
		exp = bytes.get($pos) ?? crash "Geometry.read_svg_num: exponent index out of bounds"
		if exp == 'e' or exp == 'E' {
			$pos = $pos + 1
			if $pos < len {
				exp_sign = bytes.get($pos) ?? crash "Geometry.read_svg_num: exponent sign out of bounds"
				if exp_sign == '+' or exp_sign == '-' {
					$pos = $pos + 1
				}
			}
			var $exp_digits = 0.U64
			while $pos < len and is_digit(bytes.get($pos) ?? crash "Geometry.read_svg_num: exponent digit out of bounds") {
				$exp_digits = $exp_digits + 1
				$pos = $pos + 1
			}
			if $exp_digits == 0 {
				return Err(InvalidSvgPath("Invalid exponent in SVG path."))
			}
		}
	}

	slice = bytes.sublist({ start: num_start, len: $pos - num_start })
	text = Str.from_utf8(slice) ? |_| InvalidSvgPath("Non-UTF-8 SVG path number.")
	value = F64.from_str(text) ? |_| InvalidSvgPath("Unparseable SVG path number \"${text}\".")
	if !value.is_finite() {
		return Err(NonFiniteCoordinate)
	}
	Ok({ value: normalize_zero(value), next: $pos })
}

parse_svg_path : Str, Str, U64 -> Try(List(Geometry.Feature), Geometry.Error)
parse_svg_path = |id, path, remaining_limit| {
	bytes = path.to_utf8()
	len = bytes.len()
	var $pos = skip_svg_seps(bytes, 0)
	if $pos >= len {
		return Err(InvalidSvgPath("Empty SVG path for \"${id}\"."))
	}

	var $features = []
	var $current_pts = []
	var $cmd = 0.U8
	var $cur_x = 0.0.F64
	var $cur_y = 0.0.F64
	var $start_x = 0.0.F64
	var $start_y = 0.0.F64
	var $added = 0.U64

	flush_open = |feats, pts|
		match pts {
			[] => feats
			[_] => feats.append({ id, shape: Points(pts) })
			_ => feats.append({ id, shape: Polyline(pts) })
		}

	while $pos < len {
		b = bytes.get($pos) ?? crash "Geometry.parse_svg_path: command index out of bounds"
		if is_svg_cmd(b) {
			$cmd = b
			$pos = $pos + 1
		} else if $cmd == 0 {
			return Err(InvalidSvgPath("SVG path must start with a command letter."))
		}

		match $cmd {
			'M' | 'm' => {
				if !$current_pts.is_empty() {
					$features = flush_open($features, $current_pts)
					$current_pts = []
				}
				rx = read_svg_num(bytes, $pos)?
				ry = read_svg_num(bytes, rx.next)?
				$pos = ry.next
				nx = normalize_zero(if ($cmd == 'm') $cur_x + rx.value else rx.value)
				ny = normalize_zero(if ($cmd == 'm') $cur_y + ry.value else ry.value)
				if !nx.is_finite() or !ny.is_finite() {
					return Err(NonFiniteCoordinate)
				}
				if $added >= remaining_limit {
					return Err(TooManyVertices({ limit: Geometry.max_vertices }))
				}
				$cur_x = nx
				$cur_y = ny
				$start_x = nx
				$start_y = ny
				$current_pts = [{ x: nx, y: ny }]
				$added = $added + 1
				# Implicit pairs after moveto act as lineto.
				$cmd = if ($cmd == 'm') 'l' else 'L'
			}
			'L' | 'l' => {
				if $current_pts.is_empty() {
					return Err(InvalidSvgPath("SVG lineto requires a preceding moveto."))
				}
				rx = read_svg_num(bytes, $pos)?
				ry = read_svg_num(bytes, rx.next)?
				$pos = ry.next
				nx = normalize_zero(if ($cmd == 'l') $cur_x + rx.value else rx.value)
				ny = normalize_zero(if ($cmd == 'l') $cur_y + ry.value else ry.value)
				if !nx.is_finite() or !ny.is_finite() {
					return Err(NonFiniteCoordinate)
				}
				if $added >= remaining_limit {
					return Err(TooManyVertices({ limit: Geometry.max_vertices }))
				}
				$cur_x = nx
				$cur_y = ny
				$current_pts = $current_pts.append({ x: nx, y: ny })
				$added = $added + 1
			}
			'H' | 'h' => {
				if $current_pts.is_empty() {
					return Err(InvalidSvgPath("SVG horizontal lineto requires a preceding moveto."))
				}
				rx = read_svg_num(bytes, $pos)?
				$pos = rx.next
				nx = normalize_zero(if ($cmd == 'h') $cur_x + rx.value else rx.value)
				if !nx.is_finite() {
					return Err(NonFiniteCoordinate)
				}
				if $added >= remaining_limit {
					return Err(TooManyVertices({ limit: Geometry.max_vertices }))
				}
				$cur_x = nx
				$current_pts = $current_pts.append({ x: nx, y: $cur_y })
				$added = $added + 1
			}
			'V' | 'v' => {
				if $current_pts.is_empty() {
					return Err(InvalidSvgPath("SVG vertical lineto requires a preceding moveto."))
				}
				ry = read_svg_num(bytes, $pos)?
				$pos = ry.next
				ny = normalize_zero(if ($cmd == 'v') $cur_y + ry.value else ry.value)
				if !ny.is_finite() {
					return Err(NonFiniteCoordinate)
				}
				if $added >= remaining_limit {
					return Err(TooManyVertices({ limit: Geometry.max_vertices }))
				}
				$cur_y = ny
				$current_pts = $current_pts.append({ x: $cur_x, y: ny })
				$added = $added + 1
			}
			'Z' | 'z' => {
				if $current_pts.is_empty() {
					return Err(InvalidSvgPath("SVG closepath requires a preceding moveto."))
				}
				$features = $features.append({ id, shape: Polygon($current_pts) })
				$current_pts = []
				$cur_x = $start_x
				$cur_y = $start_y
				$cmd = 0
			}
			_ => return Err(InvalidSvgPath("Unsupported SVG path command."))
		}

		$pos = skip_svg_seps(bytes, $pos)
	}

	Ok(flush_open($features, $current_pts))
}

## Empty feature lists and empty shapes are rejected.
expect {
	Geometry.build([]) == Err(EmptyFeatures)
		and Geometry.build([{ id: "empty", shape: Polyline([]) }]) == Err(EmptyFeatures)
}

## Non-finite coordinates are rejected on build.
expect {
	nan = F64.from_bits(0x7FF8000000000000)
	pos_inf = F64.from_bits(0x7FF0000000000000)
	neg_inf = F64.from_bits(0xFFF0000000000000)
	Geometry.build([{ id: "a", shape: Points([{ x: nan, y: 0.0 }]) }]) == Err(NonFiniteCoordinate)
		and Geometry.build([{ id: "b", shape: Points([{ x: 0.0, y: pos_inf }]) }]) == Err(NonFiniteCoordinate)
		and Geometry.build([{ id: "c", shape: Points([{ x: neg_inf, y: 1.0 }]) }]) == Err(NonFiniteCoordinate)
}

## Valid build computes bounds, normalizes -0.0, iterates features, and round-trips bytes.
expect {
	neg_zero = F64.from_bits(0x8000000000000000)
	features = [
		{ id: "dot", shape: Points([{ x: neg_zero, y: -2.0 }]) },
		{ id: "line", shape: Polyline([{ x: 1.0, y: 3.0 }, { x: 4.0, y: 5.0 }]) },
		{ id: "tri", shape: Polygon([{ x: -3.0, y: 0.0 }, { x: 2.0, y: 1.0 }, { x: 0.0, y: 6.0 }]) },
	]
	match Geometry.build(features) {
		Ok(g) => {
			b = g.bounds()
			b == { min_x: -3.0, min_y: -2.0, max_x: 4.0, max_y: 6.0 }
				and g.vertex_count() == 6
				and g.iter().collect() == g.features()
				and Geometry.from_bytes(g.to_bytes()) == Ok(g)
				and !g.to_inspect().is_empty()
		}
		Err(_) => Bool.False
	}
}

## SVG path parsing handles absolute and relative commands, implicit lineto, and closing.
expect {
	match Geometry.from_svg([{ id: "box", path: "M 0 0 h 10 v 5 H 0 z" }]) {
		Ok(g) =>
			g.bounds() == { min_x: 0.0, min_y: 0.0, max_x: 10.0, max_y: 5.0 }
				and g.vertex_count() == 4
				and match g.features() {
					[{ id: "box", shape: Polygon(_) }] => Bool.True
					_ => Bool.False
				}
		Err(_) => Bool.False
	}
}

## Malformed SVG paths return InvalidSvgPath.
expect {
	bad = [
		{ id: "empty", path: "   " },
		{ id: "nocmd", path: "10 20" },
		{ id: "short", path: "M 10" },
		{ id: "unknown", path: "M 0 0 Q 1 1 2 2" },
		{ id: "close_first", path: "Z" },
	]
	bad.all(
		|feature| match Geometry.from_svg([feature]) {
			Err(InvalidSvgPath(_)) => Bool.True
			_ => Bool.False
		},
	)
}

## Truncated, wrong-magic, unknown-version, and trailing bytes return CorruptBytes.
expect {
	valid_bytes = match Geometry.build([{ id: "p", shape: Points([{ x: 1.0, y: 2.0 }]) }]) {
		Ok(g) => g.to_bytes()
		Err(_) => crash "Geometry expect: failed to build valid fixture"
	}
	truncated = valid_bytes.take_first(valid_bytes.len() - 1)
	trailing = valid_bytes.append(0)
	bad_magic = valid_bytes.set(0, 0) ?? crash "Geometry expect: magic byte index out of bounds"
	bad_version = valid_bytes.set(4, 99) ?? crash "Geometry expect: version byte index out of bounds"
	[
		[],
		[1, 2, 3],
		truncated,
		trailing,
		bad_magic,
		bad_version,
	].all(|bytes| Geometry.from_bytes(bytes) == Err(CorruptBytes))
}

## Viewport calculation clamps zoom and handles degenerate zero-width/height bounds.
expect {
	vp_normal = Geometry.viewport_for_bounds({
		bounds: { min_x: 0.0, min_y: 0.0, max_x: 100.0, max_y: 50.0 },
		width: 420.0,
		height: 220.0,
		padding: 10.0,
		min_zoom: 0.5,
		max_zoom: 10.0,
	})
	vp_point = Geometry.viewport_for_bounds({
		bounds: { min_x: 5.0, min_y: 7.0, max_x: 5.0, max_y: 7.0 },
		width: 200.0,
		height: 100.0,
		padding: 10.0,
		min_zoom: 2.0,
		max_zoom: 8.0,
	})
	vp_normal.center_x == 50.0
		and vp_normal.center_y == 25.0
		and vp_normal.zoom == 4.0
		and vp_point.center_x == 5.0
		and vp_point.center_y == 7.0
		and vp_point.zoom.is_finite()
		and vp_point.zoom == 2.0
}
