<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- cdata-section-elements of xsl:output and of its parameter document
     are merged (XSLT 3.0 26.1): a and b as CDATA sections; Saxon takes
     only the document's b (Saxon difference: parameter-document-cdata-merge) -->
<xsl:output cdata-section-elements="a" parameter-document="_parameter-document-cdata.xml"/>
<xsl:template match="/"><r><a>1</a><b>2</b></r></xsl:template>
</xsl:stylesheet>
