<?xml version="1.0" encoding="UTF-8"?>
<!-- the body of xsl:key has no current template rule: xsl:next-match in
     it is XTDE0560 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:key name="k" match="*"><xsl:next-match/><xsl:text>v</xsl:text></xsl:key>
  <xsl:template match="/">
    <out><xsl:value-of select="count(key('k', 'v'))"/></out>
  </xsl:template>
</xsl:stylesheet>
