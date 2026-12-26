<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- HTML 4: only elements in no namespace are HTML elements, SVG and
     others keep their prefixes and declarations -->
<xsl:output method="html" version="4.0"/>
<xsl:template match="/">
<html xmlns:xlink="http://www.w3.org/1999/xlink"><head><title>t</title></head><body><p>x</p><svg xmlns="http://www.w3.org/2000/svg" width="1"><g><circle r="1" xlink:href="#a"/><title/></g></svg><s:svg xmlns:s="http://www.w3.org/2000/svg"><s:rect/></s:svg><m:math xmlns:m="http://www.w3.org/1998/Math/MathML"><m:mi>x</m:mi></m:math><o:p xmlns:o="urn:schemas-microsoft-com:office:office"/></body></html>
</xsl:template>
</xsl:stylesheet>
