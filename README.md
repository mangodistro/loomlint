# loomlint

Draws a weaving draft in the terminal and checks that it makes cloth: whether it holds together or comes apart in layers, how long the floats are, how many heddles each shaft needs, and which side to start the shuttle from.

This is one repeat of a pattern for a four-shaft loom. `#` is where the lengthwise thread is on top, `.` is where the crosswise one is.

```
#...
.#..
###.
##.#
```

Every thread goes over some threads and under others, and nothing floats over more than three. It still isn't one piece of cloth:

```console
$ ./loomlint -q examples/looks-fine.txt
Looks fine: 24 ends on 4 shafts, 24 picks on 4 treadles
cloth    2 separate layers
           top     12 ends on shafts 1-2, 12 picks on treadles 1-2
           bottom  12 ends on shafts 3-4, 12 picks on treadles 3-4
         the weft joins them at one edge: double-width cloth, folded at end 1 if the shuttle starts beside end 1
         to bind them into one: let end 3 go over pick 1 (tie shaft 3 to treadle 1)
floats   top: none, it is plain weave
         bottom: none, it is plain weave
heddles  6 on each shaft
edges    every turn catches the edge, whichever side the shuttle starts
```

The threads in columns 1 and 2 and rows 1 and 2 lie on top of all the others wherever they cross. In a 4x4 repeat you can confirm that by eye once you know where to look. With eight shafts you can't.

<p align="center"><img src="examples/houndstooth.svg" width="480" alt="Houndstooth cloth drawn as interlaced dark and light threads, with its threading above, tie-up in the corner and treadling at the right"></p>

That is `examples/houndstooth.txt` written out with `-o houndstooth.svg`.

## Why

Finding out at the loom means winding a warp and threading every end first. Drafting programs draw any grid they are given, and some will turn a picture into a threading and a tie-up, but [not every picture is cloth](https://www2.cs.arizona.edu/patterns/weaving/webdocs/gre_hng1.pdf) and looking at it won't tell you. The test has been in print since 1980. `loomlint` runs it on a file, along with the smaller checks that are tedious on paper, and exits non-zero when something is wrong.

## The words

Lengthwise threads are the warp, and one of them is an **end**. Crosswise threads are the weft, and one is a **pick**. Each end hangs from one of a few **shafts**; pressing a **treadle** lifts the shafts tied to it, and the pick goes through the gap. A **draft** writes that down as a threading (the shaft for each end), a tie-up (the shafts for each treadle) and a treadling (the treadle for each pick). A **float** is a thread passing over or under several others in a row.

## Install

It is one Ruby file with no gems.

```sh
curl -LO https://raw.githubusercontent.com/mangodistro/loomlint/main/loomlint
chmod +x loomlint
./loomlint --help
```

It has been tested on Ruby 3.2 only. It avoids syntax and methods newer than 2.6, but has not been run there.

## Usage

```console
$ ./loomlint --help
usage: loomlint [options] DRAFT

Draws a weaving draft (a .wif file or the text format below, "-" for standard
input), then says whether the cloth holds together, how long the floats are, how
many heddles each shaft needs, and which side to start the shuttle from.

options:
  -q, --quiet          leave out the drawing
  -b, --back           draw the cloth from the back
  -l, --layer N        draw only layer N of a layered cloth (1 is the top)
  -e, --expect N       fail unless the cloth has exactly N layers (default 1)
  -m, --max-float N    fail if a thread floats over or under more than N others
  -o, --output FILE    also write the draft as .wif, .txt or .svg
      --color WHEN     auto (default), always or never
  -h, --help           show this help
  -V, --version        show the version

text drafts, one keyword per line, "# " starts a comment:
  threading 1-4 x8          the shaft each end hangs on; also: (1-4 3-2) x4 1
  tieup 1+2 2+3 3+4 4+1     the shafts each treadle lifts (default: treadle 1
                            lifts shaft 1, and so on)
  treadling 1-4 x8          the treadle for each pick, or: as threading
  lift 1+2 2+3 3+4 4+1      the shafts lifted for each pick, instead of the
                            two lines above
  warp K4 W4                colors in order, repeated to fit; also: weft as warp
  color S #c8553d           name another color; built in: K W N R O Y G B A P T
  cloth 4x6                 instead of a draft, a picture of the cloth on the
  #..#                      lines below, # for warp on top and . for weft,
  ##..                      repeated 4 times across and 6 down
  title, shed sinking       optional

exit status: 0 the cloth is as expected, 1 it is not, 2 bad usage or draft
```

Threading goes on top, the tie-up in the corner, the treadling down the side. On a terminal the cloth is drawn in its own colors; in a pipe the dark ones become ink:

```console
$ cat examples/houndstooth.txt
# A 2/2 twill with four dark and four light threads in both directions.
title Houndstooth
threading 1-4 x8
tieup 1+2 2+3 3+4 4+1
treadling 1-4 x8
warp K4 W4
weft as warp
$ ./loomlint examples/houndstooth.txt
  ▄▀  ▄▀  ▄▀  ▄▀  ▄▀  ▄▀  ▄▀  ▄▀     ▄█▀
▄▀  ▄▀  ▄▀  ▄▀  ▄▀  ▄▀  ▄▀  ▄▀      █▀ ▄
▀▀▀▀    ▀▀▀▀    ▀▀▀▀    ▀▀▀▀
████▄ ▀█████▄ ▀█████▄ ▀█████▄ ▀█ █  ▀▄
████▀█▄ ████▀█▄ ████▀█▄ ████▀█▄  █    ▀▄
▀█▄     ▀█▄     ▀█▄     ▀█▄         ▀▄
▄ ▀█    ▄ ▀█    ▄ ▀█    ▄ ▀█          ▀▄
████▄ ▀█████▄ ▀█████▄ ▀█████▄ ▀█ █  ▀▄
████▀█▄ ████▀█▄ ████▀█▄ ████▀█▄  █    ▀▄
▀█▄     ▀█▄     ▀█▄     ▀█▄         ▀▄
▄ ▀█    ▄ ▀█    ▄ ▀█    ▄ ▀█          ▀▄
████▄ ▀█████▄ ▀█████▄ ▀█████▄ ▀█ █  ▀▄
████▀█▄ ████▀█▄ ████▀█▄ ████▀█▄  █    ▀▄
▀█▄     ▀█▄     ▀█▄     ▀█▄         ▀▄
▄ ▀█    ▄ ▀█    ▄ ▀█    ▄ ▀█          ▀▄
████▄ ▀█████▄ ▀█████▄ ▀█████▄ ▀█ █  ▀▄
████▀█▄ ████▀█▄ ████▀█▄ ████▀█▄  █    ▀▄
▀█▄     ▀█▄     ▀█▄     ▀█▄         ▀▄
▄ ▀█    ▄ ▀█    ▄ ▀█    ▄ ▀█          ▀▄

Houndstooth: 32 ends on 4 shafts, 32 picks on 4 treadles
cloth    holds together
floats   longest warp 2 (end 1 under picks 2-3), weft 2 (pick 1 under ends 1-2)
heddles  8 on each shaft
edges    start each shuttle beside end 32 and every turn catches the edge (from end 1, none do)
```

The `edges` line is about the outermost end. The weft leaves the cloth at one side and comes back in on the next pick. If the last end is up for both picks, or down for both, the weft slides past it and never wraps it, and that thread hangs loose along the whole edge. In a straight twill, which side you start from decides whether that happens at every turn or at none.

### Layers on purpose

Weaving two layers at once is an old technique, and what comes off the loom depends on the order of the picks. `--expect 2` says the layers are intended:

```console
$ ./loomlint -q --expect 2 examples/tube.txt
Tube: 32 ends on 4 shafts, 32 picks on 4 treadles
cloth    2 separate layers
           top     16 ends on shafts 1-2, 16 picks on treadles 1 3
           bottom  16 ends on shafts 3-4, 16 picks on treadles 2 4
         the weft joins them at both edges: this weaves a tube
floats   top: none, it is plain weave
         bottom: none, it is plain weave
heddles  8 on each shaft
```

Swap two picks in each round and the same threading gives a cloth twice as wide as the loom, folded along one side:

```console
$ sed 's/^treadling.*/treadling (1 2 4 3) x8/' examples/tube.txt | ./loomlint -q -e 2 - | grep weft
         the weft joins them at one edge: double-width cloth, folded at end 32 if the shuttle starts beside end 1
```

### WIF files and scripts

`.wif` is the format weaving programs exchange. This one has a common slip: the treadling runs 1 2 3 4 4 3 2 1, doubling the turn instead of pivoting on it.

```console
$ ./loomlint -q --max-float 3 examples/point-twill.wif; echo "exit status $?"
Point twill: 36 ends on 4 shafts, 32 picks on 4 treadles
cloth    holds together
floats   longest warp 4 (end 2 under picks 3-6), weft 3 (pick 1 over ends 3-5)
         over the limit of 3:
           warp 4: end 2 under picks 3-6 (and 11 ends like it)
           warp 4: end 2 over picks 7-10 (and 11 ends like it)
           warp 4: end 2 under picks 11-14 (and 11 ends like it)
           warp 4: end 2 over picks 15-18 (and 11 ends like it)
           warp 4: end 2 under picks 19-22 (and 11 ends like it)
           and 9 more
heddles  6 12 12 6 on shafts 1 to 4
edges    use floating selvedges: 7 of 31 turns miss the edge even if the shuttle starts beside end 36
notes    picks 4 and 5 are in the same shed (and 6 more pairs)
exit status 1
```

`-o` converts: any draft, including a picture, can be written as `.wif`, `.txt` or `.svg`. It refuses to write over the draft it is reading, because the comments would be lost.

## Design decisions

**It counts instead of searching a graph.** "Lies over" is a directed graph on the threads, and the layers are its strongly connected components. The first version found them that way, with Ruby's `TSort`. That recurses once per thread, and a worst-case cloth of 1,200 different threads each way overflowed the stack. The replacement gives each thread a score, the number of threads it lies over. Among `E` ends and `P` picks, the scores of any `k` ends and `l` picks add up to at most `kP + lE - kl`, and they reach that only when nothing outside the set lies on top of it, which is when the set lifts off. Sort by score and one pass finds every layer from the top down. This is Clapham's test, continued past the first split. It is fast and has no depth to run out of, but it's a good deal harder to see that it is right, so the graph search moved into the tests as a second opinion.

**The method taught for doing this by hand has a trap.** You lift one thread, then everything lying on it, and so on; if the whole cloth comes up, it is one piece. The write-up linked above says any thread will do to start. Start in the lower layer, though, and it drags the upper layer up with it, so two layers pass for one. In `looks-fine.txt` that happens from 12 of the 24 ends. There's a test for it.

**Floats are measured inside a layer.** In a two-layer cloth every upper end passes over every lower pick. Counted naively, the tube above has floats of three. Each of its layers is plain weave.

**`1 2 3 4 x8` is an error.** A person means eight rounds of 1 2 3 4; a simple grammar reads one round and seven more 4s. Both are legal drafts, so a wrong guess would go unnoticed until something looked odd. Writing `(1 2 3 4) x8` costs two characters. The rule has already rejected one draft in this repository's own tests.

**Edges are named by thread, not left and right.** WIF numbers the ends from "one edge" without saying which. The drawing has to pick a side and puts end 1 at the left, but "start beside end 32" is true however your loom or your software counts.

**One shuttle per weft color is a guess.** Drafts don't record shuttles, and the `edges` and "weaves a tube" lines need them. If two shuttles carry the same color, give the second its own name (`color WW #f3f0e6`, then `weft W WW`) and it is counted separately. Two colors on one shuttle can't be described, and those lines will be wrong. The layers, floats and heddle counts don't depend on the guess.

**Black was gray at first on 256-color terminals.** Each channel was rounded to one of six even steps, but the terminal's steps are 0, 95, 135, 175, 215 and 255, so near-black landed on 95. It now measures against the real values and the separate gray ramp, and the built-in colors were adjusted to keep their hue when rounded.

## What it doesn't know

"Holds together" means no thread can be lifted off, nothing more. A cloth with floats of fifteen can hold together and still be useless, which is what `--max-float` is for. Yarn thickness, sett and tension aren't considered, and the spacing and thickness sections of a WIF are ignored.

The verdict is for the whole cloth. Layers that are joined somewhere, as in a cloth with pockets, count as one piece.

## Tests

```sh
ruby test/all.rb
```

They need minitest and REXML, which come with Ruby. The layer finder is compared with the graph search on 1,500 random cloths, most of them assembled from one to three shuffled layers, and with trying every subset of threads on 500 small ones. It also has to agree with two theorems: a cloth where every thread passes both over and under more than a quarter of the threads it crosses is one piece, and so is every regular twill and satin. The suggested repair is applied to each layered cloth among 1,500 more, to see that it binds. Drawings and SVGs are decoded back into grids and compared with the draft. A further 1,500 drafts are damaged at random and have to end in a report or a one-line error. Each `$` transcript in this README is run again and compared.

## References

- C. R. J. Clapham, "When a fabric hangs together", *Bulletin of the London Mathematical Society* 12 (1980), 161-164. The test used here.
- C. R. J. Clapham, "The bipartite tournament associated with a fabric", *Discrete Mathematics* 57 (1985), 195-197. The one-quarter theorem.
- B. Grünbaum and G. C. Shephard, "Satins and twills: an introduction to the geometry of fabrics", *Mathematics Magazine* 53 (1980), 139-161. Where the question comes from.
- R. E. Griswold, [When a Fabric Hangs Together (Or Doesn't)](https://www2.cs.arizona.edu/patterns/weaving/webdocs/gre_hng1.pdf) (2004). A readable account of the methods.
- [WIF 1.1](https://github.com/WIF-Format/WIFStandard), the file format.

## License

MIT
