<?xml version="1.0" encoding="UTF-8"?>
<!-- copy-of() (XSLT 3.0 18.3) of an element with an xml:base: the base
     URI of the copy is that value, resolved against the static base URI
     of the call if it is relative (11.9.2), once; an absolute one stays;
     an element below it has the base URI of the copy; the copy of an
     element without an xml:base of its own keeps the base URI of the
     original (Saxon difference copy-relative-base: Saxon
     applies a relative xml:base twice; our result in
     copy-of-relative-base.ours) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xml:base="http://s/a/">
  <xsl:template match="/">
    <out orig="{base-uri(/doc/f)}" f="{base-uri(copy-of(/doc/f))}" inner="{base-uri(copy-of(/doc/f)/g)}"
         g="{base-uri(copy-of(/doc/f/g))}" abs="{base-uri(copy-of(/doc/a))}"
         context="{/doc/f/copy-of() ! base-uri(.)}" doc="{base-uri(copy-of(/)/doc/f)}">
      <xsl:variable name="c" select="copy-of(/doc/f)" xml:base="http://variable/"/>
      <v b="{base-uri($c)}"/>
    </out>
  </xsl:template>
</xsl:stylesheet>
