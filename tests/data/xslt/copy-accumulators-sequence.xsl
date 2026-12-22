<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- xsl:copy-of copy-accumulators="yes" with several nodes in select: each copy has the
     accumulator values of its original (XSLT 3.0 18.2.10) -->
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:mode use-accumulators="#all"/>
<xsl:template match="/">
  <xsl:variable name="one" as="element()*"><xsl:copy-of select="doc/chap[2]" copy-accumulators="yes"/></xsl:variable>
  <xsl:variable name="two" as="element()*"><xsl:copy-of select="doc/chap[1], doc/chap[2]" copy-accumulators="yes"/></xsl:variable>
  <out>
    <one><xsl:value-of select="$one/(accumulator-before('a:all'), accumulator-after('a:all'))"/></one>
    <two><xsl:value-of select="$two/(accumulator-before('a:all'), accumulator-after('a:all'))"/></two>
    <figs><xsl:value-of select="$two/fig/accumulator-after('a:all')"/></figs>
  </out>
</xsl:template>
</xsl:stylesheet>
