<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- parameter-document of xsl:result-document (an attribute value
     template): its parameters take precedence over the attributes -->
<xsl:output method="text"/>
<xsl:template match="/">
  <xsl:result-document parameter-document="{'_parameter-document.xml'}" method="text">
    <a><b>xyz</b></a>
  </xsl:result-document>
</xsl:template>
</xsl:stylesheet>
