; A close picket fence has repeated vertical boards separated by gaps
; with a continuous rail directly below them. Only check after a missed hive.
HiveFenceVisible(bitmap) {
	frame := GdipSearchFrame(bitmap)
	try {
		if !frame.data || frame.width < 600 || frame.height < 400
			return false
		scale := frame.height/1009
		step := Max(2,Round(4*scale))
		y := Round(frame.height*0.22)
		while y < frame.height*0.52 {
			bars := [], start := -1
			x := Round(frame.width*0.08)
			while x < frame.width*0.94 {
				if LightBoard(x,y) {
					if start < 0
						start := x
				} else if start >= 0 {
					if x-start >= 25*scale && x-start <= 93*scale
						bars.Push((x+start)//2)
					start := -1
				}
				x += step
			}
			for index, first in bars {
				if !bars.Has(index+3)
					break
				gap := (bars[index+3]-first)/3
				if gap < 68*scale || gap > 145*scale
					continue
				ok := true
				loop 3 {
					if Abs(bars[index+A_Index]-first-A_Index*gap) > gap*0.15
						ok := false
				}
				if !ok
					continue
				for dy in [0.35,0.5,0.65,0.80] {
					rail := Round(y+dy*gap), hits := 0
					loop 13 {
						if LightBoard(Round(first+gap*(A_Index-1)/4),rail)
							hits++
					}
					if hits < 12
						continue
					; Test the second rail as well, excluding round white field effects.
					lower := Round(rail+0.97*gap), lowerHits := 0, gaps := 0
					if lower >= frame.height
						continue
					loop 13 {
						px := Round(first+gap*(A_Index-1)/4)
						if LightBoard(px,lower)
							lowerHits++
						if Mod(A_Index-1,4) = 2 && !LightBoard(px,(rail+lower)//2)
							gaps++
					}
					if lowerHits >= 11 && gaps >= 2
						return true
				}
			}
			y += step*2
		}
		return false
	} finally frame.Close()

	LightBoard(px,py) {
		c := NumGet(frame.scan,py*frame.stride+px*4,"UInt")
		r := (c>>16)&255, g := (c>>8)&255, b := c&255
		return r >= 105 && Max(r,g,b)-Min(r,g,b) <= 12
	}
}
