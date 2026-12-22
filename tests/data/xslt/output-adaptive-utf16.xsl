<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- the adaptive method in UTF-16: atomic values and nodes (the xml
     method inside names UTF-16 in its declaration) -->
<xsl:output method="adaptive" encoding="UTF-16"/>
<xsl:template match="/">
  <xsl:sequence select="1, '&#xE9;'"/>
  <a>&#xE9;&#x10000;</a>
  <xsl:attribute name="b" select="'&#xE9;'"/>
</xsl:template>
</xsl:stylesheet>
