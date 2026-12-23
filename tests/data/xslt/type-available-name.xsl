<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  exclude-result-prefixes="#all" expand-text="yes">
<!-- type-available() with a string that is no EQName: XTDE1428 (XSLT 3.0
     24.1.4), as for a prefix that is not declared -->
<xsl:template match="/">
<out>
  <xsl:for-each select="'xs:int', 'int', '1x', '', 'a b', 'xs:', 'xs:int:x', 'Q{http://www.w3.org/2001/XMLSchema}1x', 'nosuch:int'">
    <t name="{.}"><xsl:try>{type-available(.)}<xsl:catch>{$err:code}</xsl:catch></xsl:try></t>
  </xsl:for-each>
</out>
</xsl:template>
</xsl:stylesheet>
