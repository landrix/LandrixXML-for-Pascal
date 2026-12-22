<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- item-separator with the text method: arrays flattened, an empty
     string an item, a white space separator kept -->
<xsl:output method="text" item-separator=" , "/>
<xsl:template match="/">
  <xsl:sequence select="[1, [2, 3]], '', 4"/>
</xsl:template>
</xsl:stylesheet>
