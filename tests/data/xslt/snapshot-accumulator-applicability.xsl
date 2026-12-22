<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- snapshot() of a node of a tree no accumulator is applicable to: none is applicable
     to the snapshot either (XSLT 3.0 18.2.10), as for copy-of() -->
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:mode use-accumulators=""/>
<xsl:template match="/">
  <out>
    <source><xsl:try><xsl:value-of select="doc/chap[1]/accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></source>
    <copy-of><xsl:try><xsl:value-of select="copy-of(doc/chap[1])/accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></copy-of>
    <snapshot><xsl:try><xsl:value-of select="snapshot(doc/chap[1])/accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></snapshot>
  </out>
</xsl:template>
</xsl:stylesheet>
