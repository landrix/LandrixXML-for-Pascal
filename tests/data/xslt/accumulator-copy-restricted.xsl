<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- a copy made by copy-of() has the accumulators applicable to the tree of its original
     (XSLT 3.0 18.2.10): none here; a plain xsl:copy-of makes a new tree, with all of them -->
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:mode use-accumulators=""/>
<xsl:template match="/">
  <xsl:variable name="c1" select="copy-of(doc/chap[2]/fig[2])"/>
  <xsl:variable name="c2" as="element()"><xsl:copy-of select="doc/chap[2]/fig[2]"/></xsl:variable>
  <out>
    <source><xsl:try><xsl:value-of select="accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></source>
    <copy-of><xsl:try><xsl:value-of select="$c1/accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></copy-of>
    <copy><xsl:try><xsl:value-of select="$c2/accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></copy>
  </out>
</xsl:template>
</xsl:stylesheet>
