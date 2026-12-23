<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  exclude-result-prefixes="#all" expand-text="yes">
<!-- xsl:evaluate: the schema-aware attribute is an attribute value
     template with a boolean value; without schemas both values give the
     same result. -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
  <xsl:for-each select="'yes', 'no', 'true', 'false', '1', '0', ' yes ', 'maybe', '', 'YES'">
    <t value="{.}"><xsl:try><xsl:evaluate xpath="'1 + 1'" schema-aware="{.}"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  </xsl:for-each>
  <t n="literal"><xsl:evaluate xpath="'data(/doc/@a) instance of xs:untypedAtomic'" context-item="." schema-aware="yes"/></t>
</out>
</xsl:template>
</xsl:stylesheet>
