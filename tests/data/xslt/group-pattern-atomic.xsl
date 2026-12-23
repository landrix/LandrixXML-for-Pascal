<?xml version="1.0" encoding="UTF-8"?>
<!-- group-starting-with and group-ending-with with atomic values, maps
     and mixed items (XSLT 3.0; XTTE1120 in XSLT 2.0) -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:template match="/">
    <out>
      <xsl:for-each-group select="1 to 10" group-starting-with=".[. mod 3 = 0]"><g v="{current-group()}"/></xsl:for-each-group>
      <xsl:for-each-group select="1 to 10" group-ending-with=".[. mod 4 = 0]"><h v="{current-group()}"/></xsl:for-each-group>
      <xsl:for-each-group select="'a', 1, /doc, 'b', 2, 3, 'c'" group-starting-with=".[. instance of xs:string]"><i n="{count(current-group())}"/></xsl:for-each-group>
      <xsl:for-each-group select="'a', /doc, 'b', /doc" group-starting-with="doc"><j n="{count(current-group())}"/></xsl:for-each-group>
      <xsl:for-each-group select="'a', 'b'" group-ending-with="."><k n="{count(current-group())}"/></xsl:for-each-group>
    </out>
  </xsl:template>
</xsl:stylesheet>
